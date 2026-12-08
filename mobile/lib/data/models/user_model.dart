/// Data model for user credentials and candidate profile matching FastAPI schemas.
class UserModel {
  final int id;
  final String email;
  final String? phoneNumber;
  final String role;
  final String authProvider;
  final String? telegramUsername;

  UserModel({
    required this.id,
    required this.email,
    this.phoneNumber,
    required this.role,
    this.authProvider = 'local',
    this.telegramUsername,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as int? ?? json['user_id'] as int? ?? 0,
      email: json['email'] as String? ?? '',
      phoneNumber: json['phone_number'] as String?,
      role: json['role'] as String? ?? 'candidate',
      authProvider: json['auth_provider'] as String? ?? 'local',
      telegramUsername: json['telegram_username'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        if (phoneNumber != null) 'phone_number': phoneNumber,
        'role': role,
        'auth_provider': authProvider,
        if (telegramUsername != null) 'telegram_username': telegramUsername,
      };
}

/// Candidate profile with skills and preferences matching ProfileResponse schema.
class ProfileModel {
  final int id;
  final int userId;
  final String fullName;
  final String? education;
  final String experienceLevel;
  final String preferredRole;
  final String preferredLocation;
  final double? expectedSalary;
  final String? avatarUrl;
  final List<String> skills;
  final String? createdAt;
  final String? updatedAt;

  ProfileModel({
    required this.id,
    required this.userId,
    required this.fullName,
    this.education,
    this.experienceLevel = 'entry',
    required this.preferredRole,
    this.preferredLocation = 'Phnom Penh',
    this.expectedSalary,
    this.avatarUrl,
    this.skills = const [],
    this.createdAt,
    this.updatedAt,
  });

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    return ProfileModel(
      id: json['id'] as int? ?? 0,
      userId: json['user_id'] as int? ?? 0,
      fullName: json['full_name'] as String? ?? '',
      education: json['education'] as String?,
      experienceLevel: json['experience_level'] as String? ?? 'entry',
      preferredRole: json['preferred_role'] as String? ?? '',
      preferredLocation: json['preferred_location'] as String? ?? 'Phnom Penh',
      expectedSalary: (json['expected_salary'] as num?)?.toDouble(),
      avatarUrl: json['avatar_url'] as String?,
      skills: (json['skills'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'full_name': fullName,
        'education': education,
        'experience_level': experienceLevel,
        'preferred_role': preferredRole,
        'preferred_location': preferredLocation,
        'expected_salary': expectedSalary,
        if (avatarUrl != null) 'avatar_url': avatarUrl,
        'skills': skills,
      };

  ProfileModel copyWith({
    int? id,
    int? userId,
    String? fullName,
    String? education,
    String? experienceLevel,
    String? preferredRole,
    String? preferredLocation,
    double? expectedSalary,
    String? avatarUrl,
    List<String>? skills,
    String? createdAt,
    String? updatedAt,
  }) {
    return ProfileModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      fullName: fullName ?? this.fullName,
      education: education ?? this.education,
      experienceLevel: experienceLevel ?? this.experienceLevel,
      preferredRole: preferredRole ?? this.preferredRole,
      preferredLocation: preferredLocation ?? this.preferredLocation,
      expectedSalary: expectedSalary ?? this.expectedSalary,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      skills: skills ?? this.skills,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
