/// Authenticated BizLedger user profile returned by FastAPI `/auth/me`.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.authUserId,
    required this.email,
    required this.fullName,
    this.phone,
    this.avatarUrl,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'].toString(),
      authUserId: json['auth_user_id'].toString(),
      email: json['email'].toString(),
      fullName: (json['full_name'] ?? '').toString(),
      phone: json['phone']?.toString(),
      avatarUrl: json['avatar_url']?.toString(),
      isActive: json['is_active'] == true,
      createdAt: DateTime.parse(json['created_at'].toString()),
      updatedAt: DateTime.parse(json['updated_at'].toString()),
    );
  }

  final String id;
  final String authUserId;
  final String email;
  final String fullName;
  final String? phone;
  final String? avatarUrl;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
}
