/// Business tenant model, memberships, invitations, and audit models.
class BusinessModel {
  const BusinessModel({
    required this.id,
    required this.name,
    required this.businessType,
    this.description,
    this.phone,
    this.email,
    this.address,
    this.city,
    required this.country,
    required this.defaultCurrency,
    this.timezone = 'Africa/Addis_Ababa',
    required this.allowNegativeStock,
    required this.ownerUserId,
    required this.isActive,
    required this.roleCode,
    required this.permissions,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BusinessModel.fromJson(Map<String, dynamic> json) {
    return BusinessModel(
      id: json['id'].toString(),
      name: json['name'].toString(),
      businessType: json['business_type'].toString(),
      description: json['description']?.toString(),
      phone: json['phone']?.toString(),
      email: json['email']?.toString(),
      address: json['address']?.toString(),
      city: json['city']?.toString(),
      country: (json['country'] ?? 'Ethiopia').toString(),
      defaultCurrency: (json['default_currency'] ?? 'ETB').toString(),
      timezone: (json['timezone'] ?? 'Africa/Addis_Ababa').toString(),
      allowNegativeStock: json['allow_negative_stock'] == true,
      ownerUserId: json['owner_user_id'].toString(),
      isActive: json['is_active'] == true,
      roleCode: (json['role_code'] ?? 'owner').toString(),
      permissions: (json['permissions'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(growable: false),
      createdAt: DateTime.parse(json['created_at'].toString()),
      updatedAt: DateTime.parse(json['updated_at'].toString()),
    );
  }

  final String id;
  final String name;
  final String businessType;
  final String? description;
  final String? phone;
  final String? email;
  final String? address;
  final String? city;
  final String country;
  final String defaultCurrency;
  final String timezone;
  final bool allowNegativeStock;
  final String ownerUserId;
  final bool isActive;
  final String roleCode;
  final List<String> permissions;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool hasPermission(String permission) => permissions.contains(permission);
  bool get isOwner => roleCode == 'owner';
}

class MembershipModel {
  const MembershipModel({
    required this.id,
    required this.businessId,
    required this.userId,
    required this.userEmail,
    required this.userFullName,
    required this.roleCode,
    required this.roleName,
    required this.status,
    this.joinedAt,
    required this.createdAt,
  });

  factory MembershipModel.fromJson(Map<String, dynamic> json) {
    return MembershipModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      userId: json['user_id'].toString(),
      userEmail: json['user_email'].toString(),
      userFullName: (json['user_full_name'] ?? '').toString(),
      roleCode: json['role_code'].toString(),
      roleName: json['role_name'].toString(),
      status: json['status'].toString(),
      joinedAt: json['joined_at'] != null
          ? DateTime.parse(json['joined_at'].toString())
          : null,
      createdAt: DateTime.parse(json['created_at'].toString()),
    );
  }

  final String id;
  final String businessId;
  final String userId;
  final String userEmail;
  final String userFullName;
  final String roleCode;
  final String roleName;
  final String status;
  final DateTime? joinedAt;
  final DateTime createdAt;
}

class InvitationModel {
  const InvitationModel({
    required this.id,
    required this.businessId,
    required this.businessName,
    required this.email,
    required this.roleCode,
    required this.roleName,
    required this.status,
    required this.invitedByUserId,
    required this.invitedByName,
    required this.expiresAt,
    this.acceptedAt,
    required this.createdAt,
  });

  factory InvitationModel.fromJson(Map<String, dynamic> json) {
    return InvitationModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      businessName: json['business_name'].toString(),
      email: json['email'].toString(),
      roleCode: json['role_code'].toString(),
      roleName: json['role_name'].toString(),
      status: json['status'].toString(),
      invitedByUserId: json['invited_by_user_id'].toString(),
      invitedByName: json['invited_by_name'].toString(),
      expiresAt: DateTime.parse(json['expires_at'].toString()),
      acceptedAt: json['accepted_at'] != null
          ? DateTime.parse(json['accepted_at'].toString())
          : null,
      createdAt: DateTime.parse(json['created_at'].toString()),
    );
  }

  final String id;
  final String businessId;
  final String businessName;
  final String email;
  final String roleCode;
  final String roleName;
  final String status;
  final String invitedByUserId;
  final String invitedByName;
  final DateTime expiresAt;
  final DateTime? acceptedAt;
  final DateTime createdAt;
}

class InvitationCreateResult {
  const InvitationCreateResult({
    required this.invitation,
    required this.inviteToken,
  });

  factory InvitationCreateResult.fromJson(Map<String, dynamic> json) {
    return InvitationCreateResult(
      invitation: InvitationModel.fromJson(
        json['invitation'] as Map<String, dynamic>,
      ),
      inviteToken: json['invite_token'].toString(),
    );
  }

  final InvitationModel invitation;
  final String inviteToken;
}

class AuditLogModel {
  const AuditLogModel({
    required this.id,
    required this.businessId,
    required this.actorUserId,
    required this.actorName,
    required this.action,
    required this.targetType,
    required this.targetId,
    this.detailsJson,
    required this.createdAt,
  });

  factory AuditLogModel.fromJson(Map<String, dynamic> json) {
    return AuditLogModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      actorUserId: json['actor_user_id'].toString(),
      actorName: json['actor_name'].toString(),
      action: json['action'].toString(),
      targetType: json['target_type'].toString(),
      targetId: json['target_id'].toString(),
      detailsJson: json['details_json']?.toString(),
      createdAt: DateTime.parse(json['created_at'].toString()),
    );
  }

  final String id;
  final String businessId;
  final String actorUserId;
  final String actorName;
  final String action;
  final String targetType;
  final String targetId;
  final String? detailsJson;
  final DateTime createdAt;
}
