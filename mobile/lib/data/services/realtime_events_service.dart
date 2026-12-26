import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/config/app_config.dart';

/// Parsed Server-Sent Events (SSE) frame.
class SseEvent {
  final String event;
  final String? id;
  final Map<String, dynamic> data;

  const SseEvent({
    required this.event,
    this.id,
    required this.data,
  });
}

/// Incremental UTF-8 line parser for standard `text/event-stream` payloads.
/// Safe across arbitrary TCP chunk boundaries.
class SseFrameParser {
  String _buffer = '';
  String _currentEvent = 'message';
  String? _currentId;
  final List<String> _dataLines = [];

  /// Feeds raw UTF-8 chunk text and returns any completed [SseEvent] frames.
  List<SseEvent> addChunk(String chunk) {
    final normalized = chunk.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    _buffer += normalized;
    final events = <SseEvent>[];

    while (true) {
      final newlineIdx = _buffer.indexOf('\n');
      if (newlineIdx == -1) break;
      final line = _buffer.substring(0, newlineIdx);
      _buffer = _buffer.substring(newlineIdx + 1);

      if (line.isEmpty) {
        final built = _flush();
        if (built != null) events.add(built);
        continue;
      }
      if (line.startsWith(':')) {
        // SSE comment / keep-alive
        continue;
      }
      if (line.startsWith('event:')) {
        _currentEvent = line.substring(6).trim();
      } else if (line.startsWith('id:')) {
        _currentId = line.substring(3).trim();
      } else if (line.startsWith('data:')) {
        _dataLines.add(line.substring(5).trimLeft());
      }
    }

    return events;
  }

  SseEvent? _flush() {
    if (_dataLines.isEmpty) {
      _currentEvent = 'message';
      _currentId = null;
      return null;
    }
    final rawData = _dataLines.join('\n').trim();
    final eventName = _currentEvent.isEmpty ? 'message' : _currentEvent;
    final eventId = _currentId;

    _dataLines.clear();
    _currentEvent = 'message';
    _currentId = null;

    Map<String, dynamic> parsed = {};
    if (rawData.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawData);
        if (decoded is Map<String, dynamic>) {
          parsed = decoded;
        } else {
          parsed = {'raw': decoded};
        }
      } catch (_) {
        parsed = {'raw': rawData};
      }
    }

    return SseEvent(event: eventName, id: eventId, data: parsed);
  }

  void reset() {
    _buffer = '';
    _currentEvent = 'message';
    _currentId = null;
    _dataLines.clear();
  }
}

/// Persistent real-time Server-Sent Events (SSE) client for EP-46
/// (`GET /api/v1/events/stream`).
///
/// Delivers sub-second `jobs_updated` notifications while the app is open,
/// using zero extra dependencies, automatic exponential backoff on transient
/// drops, and graceful pause if the server does not yet expose EP-46.
class RealtimeEventsService {
  final http.Client Function() _clientFactory;
  final String Function() _baseUrlProvider;

  http.Client? _activeClient;
  StreamSubscription<String>? _subscription;
  Timer? _reconnectTimer;

  bool _running = false;
  int _retryAttempt = 0;
  String? _activeToken;
  void Function(Map<String, dynamic> payload)? _onJobsUpdated;
  void Function(bool connected)? _onConnectionChanged;

  RealtimeEventsService({
    http.Client Function()? clientFactory,
    String Function()? baseUrlProvider,
  })  : _clientFactory = clientFactory ?? http.Client.new,
        _baseUrlProvider = baseUrlProvider ?? (() => AppConfig.apiBaseUrl);

  bool get isRunning => _running;

  /// Connects to `GET /api/v1/events/stream` with the candidate's Bearer JWT.
  void connect({
    required String token,
    required void Function(Map<String, dynamic> payload) onJobsUpdated,
    void Function(bool connected)? onConnectionChanged,
  }) {
    final cleanToken = token.trim();
    if (cleanToken.isEmpty) return;

    if (_running && _activeToken == cleanToken) {
      _onJobsUpdated = onJobsUpdated;
      _onConnectionChanged = onConnectionChanged;
      return;
    }

    disconnect();
    _running = true;
    _retryAttempt = 0;
    _activeToken = cleanToken;
    _onJobsUpdated = onJobsUpdated;
    _onConnectionChanged = onConnectionChanged;
    _openStream();
  }

  Future<void> _openStream() async {
    if (!_running || _activeToken == null) return;

    _cleanupSocket();
    final client = _clientFactory();
    _activeClient = client;

    final base = _baseUrlProvider().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/events/stream');
    final request = http.Request('GET', uri)
      ..headers['Authorization'] = 'Bearer $_activeToken'
      ..headers['Accept'] = 'text/event-stream'
      ..headers['Cache-Control'] = 'no-cache';

    try {
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 20));

      if (!_running) {
        client.close();
        return;
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        // Token expired/invalid — stop retrying until next login.
        _onConnectionChanged?.call(false);
        disconnect();
        return;
      }

      if (response.statusCode == 404 || response.statusCode == 405) {
        // Backend has not yet deployed EP-46 — back off quietly for 5 minutes
        // so the safety fallback poll keeps working with zero wasted battery.
        _onConnectionChanged?.call(false);
        _scheduleReconnect(fixedDelay: const Duration(minutes: 5));
        return;
      }

      if (response.statusCode != 200) {
        _onConnectionChanged?.call(false);
        _scheduleReconnect();
        return;
      }

      _retryAttempt = 0;
      _onConnectionChanged?.call(true);

      final parser = SseFrameParser();
      _subscription = response.stream
          .transform(utf8.decoder)
          .listen(
            (chunk) {
              for (final frame in parser.addChunk(chunk)) {
                if (frame.event == 'jobs_updated') {
                  _onJobsUpdated?.call(frame.data);
                }
              }
            },
            onError: (_) {
              _onConnectionChanged?.call(false);
              if (_running) _scheduleReconnect();
            },
            onDone: () {
              _onConnectionChanged?.call(false);
              if (_running) _scheduleReconnect();
            },
            cancelOnError: true,
          );
    } catch (_) {
      _onConnectionChanged?.call(false);
      if (_running) _scheduleReconnect();
    }
  }

  void _scheduleReconnect({Duration? fixedDelay}) {
    _cleanupSocket();
    if (!_running) return;
    _reconnectTimer?.cancel();

    final delay = fixedDelay ??
        Duration(
          seconds: (3 * (1 << _retryAttempt.clamp(0, 4))).clamp(3, 60),
        );
    _retryAttempt = (_retryAttempt + 1).clamp(0, 6);

    _reconnectTimer = Timer(delay, () {
      if (_running) _openStream();
    });
  }

  void _cleanupSocket() {
    _subscription?.cancel();
    _subscription = null;
    try {
      _activeClient?.close();
    } catch (_) {}
    _activeClient = null;
  }

  /// Cleanly disconnects the active SSE stream and cancels pending reconnects.
  void disconnect() {
    _running = false;
    _activeToken = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cleanupSocket();
    _onConnectionChanged?.call(false);
  }

  void dispose() {
    disconnect();
    _onJobsUpdated = null;
    _onConnectionChanged = null;
  }
}
