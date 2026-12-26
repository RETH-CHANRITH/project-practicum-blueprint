import BackgroundTasks
import Flutter
import Foundation
import Security
import UserNotifications

/// Native iOS background job-alert scheduler powered by `BGAppRefreshTask`.
///
/// Works on both Free Personal Apple IDs and paid Apple Developer accounts:
///   - Stores the candidate Bearer JWT securely in iOS Keychain
///     (`kSecAttrAccessibleAfterFirstUnlock`) so background fetches work even
///     while the iPhone screen is locked.
///   - Periodically wakes up in the background to query
///     `GET /api/v1/recommendations?limit=25` via lightweight `URLSession`
///     (without booting Flutter) and posts native Lock Screen & Notification
///     Center banners for unseen high-match jobs.
final class BackgroundAlertManager {
  static let shared = BackgroundAlertManager()

  static let taskIdentifier = "com.jobmatch.jobmatchApp.jobAlerts"
  static let channelName = "com.jobmatch.app/background_alerts"

  private static let keychainService = "com.jobmatch.jobmatchApp.bgAlerts"
  private static let keychainAccount = "candidate_jwt"

  private enum DefaultsKey {
    static let userId = "jm_bg_user_id"
    static let apiBaseUrl = "jm_bg_api_base_url"
    static let enabled = "jm_bg_enabled"
    static let isKhmer = "jm_bg_is_khmer"
    static let threshold = "jm_bg_threshold"
    static let seenJobIds = "jm_bg_seen_job_ids"
    static let nativeNotifiedJobIds = "jm_bg_native_notified_job_ids"
  }

  private var isRegistered = false
  private var channel: FlutterMethodChannel?

  private init() {}

  /// Must be called once during `application(_:didFinishLaunchingWithOptions:)`.
  func registerBackgroundTask() {
    guard !isRegistered else { return }
    isRegistered = true
    BGTaskScheduler.shared.register(
      forTaskWithIdentifier: Self.taskIdentifier,
      using: nil
    ) { [weak self] task in
      guard let refreshTask = task as? BGAppRefreshTask else {
        task.setTaskCompleted(success: false)
        return
      }
      self?.handleAppRefresh(task: refreshTask)
    }
  }

  /// Attaches the Flutter `MethodChannel` bridge for syncing auth & preferences.
  func attachMethodChannel(binaryMessenger: FlutterBinaryMessenger) {
    let methodChannel = FlutterMethodChannel(
      name: Self.channelName,
      binaryMessenger: binaryMessenger
    )
    methodChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      switch call.method {
      case "syncConfig":
        if let args = call.arguments as? [String: Any] {
          self.syncConfig(args: args)
        }
        result(nil)
      case "clearConfig":
        self.clearConfig()
        result(nil)
      case "consumeNotifiedJobIds":
        let args = call.arguments as? [String: Any]
        let requestedUserId = (args?["userId"] as? NSNumber)?.intValue ?? 0
        result(self.consumeNativeNotifiedJobIds(forUserId: requestedUserId))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = methodChannel
  }

  /// Persists config & JWT securely and schedules (or cancels) background refresh.
  func syncConfig(args: [String: Any]) {
    let defaults = UserDefaults.standard
    let userId = (args["userId"] as? NSNumber)?.intValue ?? 0
    let token = (args["token"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let apiBaseUrl = (args["apiBaseUrl"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let enabled = args["enabled"] as? Bool ?? true
    let isKhmer = args["isKhmer"] as? Bool ?? false
    let threshold = args["threshold"] as? Int ?? 68
    let incomingSeen = (args["seenJobIds"] as? [NSNumber])?.map { $0.intValue } ?? []

    guard userId > 0, !token.isEmpty else {
      clearConfig()
      return
    }

    // Strict per-account isolation: if a different user signed in without
    // hitting explicit logout, reset prior account's seen/notified caches.
    let previousUserId = defaults.integer(forKey: DefaultsKey.userId)
    if previousUserId != 0 && previousUserId != userId {
      defaults.removeObject(forKey: DefaultsKey.seenJobIds)
      defaults.removeObject(forKey: DefaultsKey.nativeNotifiedJobIds)
    }

    saveTokenToKeychain(token)
    defaults.set(userId, forKey: DefaultsKey.userId)
    if !apiBaseUrl.isEmpty {
      defaults.set(apiBaseUrl, forKey: DefaultsKey.apiBaseUrl)
    }
    defaults.set(enabled, forKey: DefaultsKey.enabled)
    defaults.set(isKhmer, forKey: DefaultsKey.isKhmer)
    defaults.set(threshold, forKey: DefaultsKey.threshold)

    var mergedSeen = Set(defaults.array(forKey: DefaultsKey.seenJobIds) as? [Int] ?? [])
    mergedSeen.formUnion(incomingSeen)
    let capped = Array(mergedSeen.sorted().suffix(300))
    defaults.set(capped, forKey: DefaultsKey.seenJobIds)

    if enabled {
      scheduleNextRefresh()
    } else {
      BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
    }
  }

  /// Immediately wipes stored credentials and cancels pending background refreshes.
  func clearConfig() {
    deleteTokenFromKeychain()
    let defaults = UserDefaults.standard
    defaults.removeObject(forKey: DefaultsKey.userId)
    defaults.removeObject(forKey: DefaultsKey.apiBaseUrl)
    defaults.removeObject(forKey: DefaultsKey.enabled)
    defaults.removeObject(forKey: DefaultsKey.isKhmer)
    defaults.removeObject(forKey: DefaultsKey.threshold)
    defaults.removeObject(forKey: DefaultsKey.seenJobIds)
    defaults.removeObject(forKey: DefaultsKey.nativeNotifiedJobIds)
    BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
  }

  /// Returns and clears job IDs already alerted natively for [userId].
  func consumeNativeNotifiedJobIds(forUserId userId: Int) -> [Int] {
    let defaults = UserDefaults.standard
    let storedUserId = defaults.integer(forKey: DefaultsKey.userId)
    guard userId > 0, storedUserId == userId else { return [] }
    let ids = defaults.array(forKey: DefaultsKey.nativeNotifiedJobIds) as? [Int] ?? []
    if !ids.isEmpty {
      defaults.removeObject(forKey: DefaultsKey.nativeNotifiedJobIds)
    }
    return ids
  }

  /// Submits the next `BGAppRefreshTaskRequest` (earliest 15 min from now).
  func scheduleNextRefresh() {
    let defaults = UserDefaults.standard
    guard defaults.bool(forKey: DefaultsKey.enabled),
          let token = readTokenFromKeychain(),
          !token.isEmpty
    else {
      return
    }

    let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
    request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
    do {
      try BGTaskScheduler.shared.submit(request)
    } catch {
      // Simulator or Low Power Mode may decline scheduling; fail silently.
    }
  }

  private func handleAppRefresh(task: BGAppRefreshTask) {
    // Always schedule the next wake-up window first.
    scheduleNextRefresh()

    let completionLock = NSLock()
    var didComplete = false
    let completeOnce: (Bool) -> Void = { success in
      completionLock.lock()
      defer { completionLock.unlock() }
      guard !didComplete else { return }
      didComplete = true
      task.setTaskCompleted(success: success)
    }

    let defaults = UserDefaults.standard
    let requestUserId = defaults.integer(forKey: DefaultsKey.userId)
    guard requestUserId > 0,
          defaults.bool(forKey: DefaultsKey.enabled),
          let token = readTokenFromKeychain(),
          !token.isEmpty
    else {
      completeOnce(true)
      return
    }

    let baseUrl = (defaults.string(forKey: DefaultsKey.apiBaseUrl) ?? "https://jobmatchcambodia.app/api/v1")
      .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard let url = URL(string: "\(baseUrl)/recommendations?limit=25") else {
      completeOnce(false)
      return
    }

    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = 18
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")

    let dataTask = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
      guard let self else {
        completeOnce(false)
        return
      }
      // Verify user has not logged out or switched accounts while request was in flight.
      let liveDefaults = UserDefaults.standard
      guard liveDefaults.bool(forKey: DefaultsKey.enabled),
            liveDefaults.integer(forKey: DefaultsKey.userId) == requestUserId
      else {
        completeOnce(true)
        return
      }
      guard error == nil,
            let httpResponse = response as? HTTPURLResponse
      else {
        completeOnce(false)
        return
      }
      if httpResponse.statusCode == 401 || httpResponse.statusCode == 403 {
        // Token expired/revoked on server — clear credentials & stop polling.
        self.clearConfig()
        completeOnce(true)
        return
      }
      guard httpResponse.statusCode == 200, let data else {
        completeOnce(false)
        return
      }

      self.processRecommendationsPayload(data: data, expectedUserId: requestUserId) {
        completeOnce(true)
      }
    }

    task.expirationHandler = {
      dataTask.cancel()
      completeOnce(false)
    }
    dataTask.resume()
  }

  private func processRecommendationsPayload(
    data: Data,
    expectedUserId: Int,
    completion: @escaping () -> Void
  ) {
    let defaults = UserDefaults.standard
    guard defaults.bool(forKey: DefaultsKey.enabled),
          defaults.integer(forKey: DefaultsKey.userId) == expectedUserId,
          let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
    else {
      completion()
      return
    }
    let isKhmer = defaults.bool(forKey: DefaultsKey.isKhmer)
    let threshold = defaults.object(forKey: DefaultsKey.threshold) as? Int ?? 68
    var seenIds = Set(defaults.array(forKey: DefaultsKey.seenJobIds) as? [Int] ?? [])
    var nativeNotified = Set(defaults.array(forKey: DefaultsKey.nativeNotifiedJobIds) as? [Int] ?? [])

    struct CandidateMatch {
      let jobId: Int
      let title: String
      let company: String
      let score: Int
    }

    var unseenHigh: [CandidateMatch] = []
    for item in items {
      guard let job = item["job"] as? [String: Any],
            let jobId = (job["id"] as? NSNumber)?.intValue,
            !seenIds.contains(jobId)
      else {
        continue
      }

      let score = Self.computeMatchScore(item: item)
      guard score >= threshold else { continue }

      let title = (job["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let rawCompany = (job["company"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let company = rawCompany.isEmpty ? (isKhmer ? "ក្រុមហ៊ុននៅកម្ពុជា" : "Cambodia Employer") : rawCompany
      guard !title.isEmpty else { continue }

      unseenHigh.append(CandidateMatch(jobId: jobId, title: title, company: company, score: score))
    }

    guard !unseenHigh.isEmpty else {
      completion()
      return
    }

    unseenHigh.sort { $0.score > $1.score }
    let toAlert = Array(unseenHigh.prefix(2))

    for match in unseenHigh {
      seenIds.insert(match.jobId)
    }
    for match in toAlert {
      nativeNotified.insert(match.jobId)
    }

    defaults.set(Array(seenIds.sorted().suffix(300)), forKey: DefaultsKey.seenJobIds)
    defaults.set(Array(nativeNotified.sorted().suffix(100)), forKey: DefaultsKey.nativeNotifiedJobIds)

    let center = UNUserNotificationCenter.current()
    let group = DispatchGroup()

    for match in toAlert {
      group.enter()
      let content = UNMutableNotificationContent()
      content.title = isKhmer
        ? "ការងារសមស្របខ្ពស់ • \(match.score)%"
        : "\(match.score)% Match • Strong Fit"
      content.body = isKhmer
        ? "\(match.title) នៅ \(match.company) សមស្របខ្លាំងនឹងជំនាញរបស់អ្នក!"
        : "\(match.title) at \(match.company) strongly fits your skills & profile."
      content.sound = .default
      content.userInfo = [
        "job_id": match.jobId,
        "payload": "\(match.jobId)",
      ]

      let req = UNNotificationRequest(
        identifier: "jobmatch_bg_\(match.jobId)",
        content: content,
        trigger: nil
      )
      center.add(req) { _ in
        group.leave()
      }
    }

    group.notify(queue: .global(qos: .utility)) {
      completion()
    }
  }

  private static func computeMatchScore(item: [String: Any]) -> Int {
    let ranking = (item["ranking_score"] as? NSNumber)?.doubleValue ?? 0.0
    if ranking > 0.0 {
      let scaled = ranking <= 1.0 ? (ranking * 100.0).rounded() : ranking.rounded()
      return max(0, min(100, Int(scaled)))
    }
    let rawMatch = (item["match_score"] as? NSNumber)?.doubleValue ?? 0.0
    if rawMatch > 0.0 {
      let scaled = rawMatch <= 1.0 ? (rawMatch * 100.0).rounded() : rawMatch.rounded()
      return max(0, min(100, Int(scaled)))
    }
    let skillCov = (item["required_skill_coverage"] as? NSNumber)?.doubleValue ?? 0.0
    let semantic = (item["semantic_similarity"] as? NSNumber)?.doubleValue ?? 0.0
    let blended = ((skillCov * 0.7) + (semantic * 0.3)) * 100.0
    return max(0, min(100, Int(blended.rounded())))
  }

  // MARK: - Keychain Helpers

  private func saveTokenToKeychain(_ token: String) {
    guard let data = token.data(using: .utf8) else { return }
    deleteTokenFromKeychain()
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
      kSecAttrAccount as String: Self.keychainAccount,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
      kSecValueData as String: data,
    ]
    SecItemAdd(query as CFDictionary, nil)
  }

  private func readTokenFromKeychain() -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
      kSecAttrAccount as String: Self.keychainAccount,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private func deleteTokenFromKeychain() {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
      kSecAttrAccount as String: Self.keychainAccount,
    ]
    SecItemDelete(query as CFDictionary)
  }
}
