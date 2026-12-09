import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';

/// Repository for businesses, memberships, invitations, ownership transfer, and audit logs.
abstract class BusinessRepository {
  Future<List<BusinessModel>> listMyBusinesses();
  Future<BusinessModel> createBusiness({
    required String name,
    required String businessType,
    String? description,
    String? phone,
    String? email,
    String? address,
    String? city,
    String country = 'Ethiopia',
    String defaultCurrency = 'ETB',
    String timezone = 'Africa/Addis_Ababa',
    bool allowNegativeStock = false,
  });
  Future<BusinessModel> updateBusiness(
    String businessId, {
    String? name,
    String? businessType,
    String? description,
    String? phone,
    String? email,
    String? address,
    String? city,
    String? country,
    String? defaultCurrency,
    String? timezone,
    bool? allowNegativeStock,
  });
  Future<void> archiveBusiness(String businessId);

  Future<List<MembershipModel>> listMemberships(String businessId);
  Future<MembershipModel> updateMembership(
    String businessId,
    String membershipId, {
    String? roleCode,
    String? status,
  });
  Future<void> removeMembership(String businessId, String membershipId);
  Future<BusinessModel> transferOwnership(
    String businessId,
    String targetMembershipId,
  );

  Future<List<InvitationModel>> listBusinessInvitations(String businessId);
  Future<InvitationCreateResult> createInvitation(
    String businessId, {
    required String email,
    required String roleCode,
    int expiresInDays = 7,
  });
  Future<InvitationModel> revokeInvitation(
    String businessId,
    String invitationId,
  );
  Future<List<InvitationModel>> listMyPendingInvitations();
  Future<MembershipModel> acceptInvitationById(String invitationId);
  Future<MembershipModel> acceptInvitationByToken(String inviteToken);

  Future<List<AuditLogModel>> listAuditLogs(String businessId);
}

class RemoteBusinessRepository implements BusinessRepository {
  RemoteBusinessRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<BusinessModel>> listMyBusinesses() async {
    final json = await _api.get('/businesses') as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => BusinessModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<BusinessModel> createBusiness({
    required String name,
    required String businessType,
    String? description,
    String? phone,
    String? email,
    String? address,
    String? city,
    String country = 'Ethiopia',
    String defaultCurrency = 'ETB',
    String timezone = 'Africa/Addis_Ababa',
    bool allowNegativeStock = false,
  }) async {
    final json = await _api.post(
      '/businesses',
      data: {
        'name': name.trim(),
        'business_type': businessType.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (address != null && address.trim().isNotEmpty)
          'address': address.trim(),
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        'country': country.trim(),
        'default_currency': defaultCurrency.trim().toUpperCase(),
        'timezone': timezone.trim(),
        'allow_negative_stock': allowNegativeStock,
      },
    ) as Map<String, dynamic>;
    return BusinessModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<BusinessModel> updateBusiness(
    String businessId, {
    String? name,
    String? businessType,
    String? description,
    String? phone,
    String? email,
    String? address,
    String? city,
    String? country,
    String? defaultCurrency,
    String? timezone,
    bool? allowNegativeStock,
  }) async {
    final payload = <String, dynamic>{};
    if (name != null) payload['name'] = name.trim();
    if (businessType != null) payload['business_type'] = businessType.trim();
    if (description != null) {
      payload['description'] =
          description.trim().isEmpty ? null : description.trim();
    }
    if (phone != null) {
      payload['phone'] = phone.trim().isEmpty ? null : phone.trim();
    }
    if (email != null) {
      payload['email'] = email.trim().isEmpty ? null : email.trim();
    }
    if (address != null) {
      payload['address'] = address.trim().isEmpty ? null : address.trim();
    }
    if (city != null) payload['city'] = city.trim().isEmpty ? null : city.trim();
    if (country != null) payload['country'] = country.trim();
    if (defaultCurrency != null) {
      payload['default_currency'] = defaultCurrency.trim().toUpperCase();
    }
    if (timezone != null) payload['timezone'] = timezone.trim();
    if (allowNegativeStock != null) {
      payload['allow_negative_stock'] = allowNegativeStock;
    }

    final json = await _api.patch(
      '/businesses/$businessId',
      data: payload,
    ) as Map<String, dynamic>;
    return BusinessModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<void> archiveBusiness(String businessId) async {
    await _api.post('/businesses/$businessId/archive');
  }

  @override
  Future<List<MembershipModel>> listMemberships(String businessId) async {
    final json = await _api.get('/businesses/$businessId/memberships')
        as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => MembershipModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<MembershipModel> updateMembership(
    String businessId,
    String membershipId, {
    String? roleCode,
    String? status,
  }) async {
    final json = await _api.patch(
      '/businesses/$businessId/memberships/$membershipId',
      data: {
        if (roleCode != null) 'role_code': roleCode,
        if (status != null) 'status': status,
      },
    ) as Map<String, dynamic>;
    return MembershipModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<void> removeMembership(String businessId, String membershipId) async {
    await _api.delete('/businesses/$businessId/memberships/$membershipId');
  }

  @override
  Future<BusinessModel> transferOwnership(
    String businessId,
    String targetMembershipId,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/transfer-ownership',
      data: {'target_membership_id': targetMembershipId},
    ) as Map<String, dynamic>;
    return BusinessModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<InvitationModel>> listBusinessInvitations(
    String businessId,
  ) async {
    final json = await _api.get('/businesses/$businessId/invitations')
        as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => InvitationModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<InvitationCreateResult> createInvitation(
    String businessId, {
    required String email,
    required String roleCode,
    int expiresInDays = 7,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/invitations',
      data: {
        'email': email.trim().toLowerCase(),
        'role_code': roleCode,
        'expires_in_days': expiresInDays,
      },
    ) as Map<String, dynamic>;
    return InvitationCreateResult.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<InvitationModel> revokeInvitation(
    String businessId,
    String invitationId,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/invitations/$invitationId/revoke',
    ) as Map<String, dynamic>;
    return InvitationModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<InvitationModel>> listMyPendingInvitations() async {
    final json = await _api.get('/invitations/pending') as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => InvitationModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<MembershipModel> acceptInvitationById(String invitationId) async {
    final json = await _api.post('/invitations/$invitationId/accept')
        as Map<String, dynamic>;
    return MembershipModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<MembershipModel> acceptInvitationByToken(String inviteToken) async {
    final json = await _api.post(
      '/invitations/accept-by-token',
      data: {'invite_token': inviteToken.trim()},
    ) as Map<String, dynamic>;
    return MembershipModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<AuditLogModel>> listAuditLogs(String businessId) async {
    final json = await _api.get('/businesses/$businessId/audit-logs')
        as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => AuditLogModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }
}

final businessRepositoryProvider = Provider<BusinessRepository>(
  (ref) => RemoteBusinessRepository(ref.watch(apiClientProvider)),
);
