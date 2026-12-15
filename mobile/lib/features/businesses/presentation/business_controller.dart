import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/storage/secure_storage_service.dart';
import 'package:bizledger/features/businesses/data/business_repository.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
import 'package:bizledger/features/categories/presentation/category_controller.dart';
import 'package:bizledger/features/customers/presentation/customer_controller.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';
import 'package:bizledger/features/purchases/presentation/purchase_controller.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';
import 'package:bizledger/features/suppliers/presentation/supplier_controller.dart';
import 'package:bizledger/features/analytics/presentation/analytics_controller.dart';
import 'package:bizledger/features/finance/presentation/finance_controller.dart';
import 'package:bizledger/features/ai/presentation/ai_controller.dart';
import 'package:bizledger/features/integrations/presentation/integration_controller.dart';
import 'package:bizledger/features/notifications/presentation/notification_controller.dart';

class BusinessState {
  const BusinessState({
    this.businesses = const [],
    this.activeBusiness,
    this.isLoading = false,
    this.hasLoaded = false,
    this.errorMessage,
  });

  final List<BusinessModel> businesses;
  final BusinessModel? activeBusiness;
  final bool isLoading;
  final bool hasLoaded;
  final String? errorMessage;

  BusinessState copyWith({
    List<BusinessModel>? businesses,
    BusinessModel? activeBusiness,
    bool clearActive = false,
    bool? isLoading,
    bool? hasLoaded,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BusinessState(
      businesses: businesses ?? this.businesses,
      activeBusiness:
          clearActive ? null : (activeBusiness ?? this.activeBusiness),
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class BusinessController extends Notifier<BusinessState> {
  @override
  BusinessState build() => const BusinessState();

  void _resetBusinessScopedFilters() {
    ref.read(productFilterProvider.notifier).reset();
    ref.read(categorySearchProvider.notifier).state = '';
    ref.read(customerFilterProvider.notifier).reset();
    ref.read(supplierFilterProvider.notifier).reset();
    ref.read(saleFilterProvider.notifier).reset();
    ref.read(purchaseFilterProvider.notifier).reset();
    ref.read(expensePaymentFilterProvider.notifier).state = null;
    ref.read(analyticsWindowProvider.notifier).reset();
    ref.read(smsCandidateFilterProvider.notifier).state = 'pending';
    ref.read(notificationsUnreadOnlyProvider.notifier).state = false;
    ref.read(aiProposalFilterProvider.notifier).state = null;
  }

  Future<void> loadBusinesses() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final items =
          await ref.read(businessRepositoryProvider).listMyBusinesses();
      final savedId =
          await ref.read(secureStorageProvider).readActiveBusinessId();

      BusinessModel? selected;
      if (savedId != null) {
        for (final biz in items) {
          if (biz.id == savedId) {
            selected = biz;
            break;
          }
        }
      }
      selected ??= items.length == 1 ? items.first : null;
      if (selected != null) {
        await ref.read(secureStorageProvider).saveActiveBusinessId(selected.id);
      } else {
        await ref.read(secureStorageProvider).saveActiveBusinessId(null);
      }

      state = BusinessState(
        businesses: items,
        activeBusiness: selected,
        isLoading: false,
        hasLoaded: true,
      );
    } catch (exc) {
      state = state.copyWith(
        isLoading: false,
        hasLoaded: true,
        errorMessage: exc.toString(),
      );
    }
  }

  Future<void> selectBusiness(BusinessModel business) async {
    await ref.read(secureStorageProvider).saveActiveBusinessId(business.id);
    state = state.copyWith(activeBusiness: business, clearError: true);
    _resetBusinessScopedFilters();
  }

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
    final created = await ref.read(businessRepositoryProvider).createBusiness(
          name: name,
          businessType: businessType,
          description: description,
          phone: phone,
          email: email,
          address: address,
          city: city,
          country: country,
          defaultCurrency: defaultCurrency,
          timezone: timezone,
          allowNegativeStock: allowNegativeStock,
        );
    final updatedList = [...state.businesses, created];
    await ref.read(secureStorageProvider).saveActiveBusinessId(created.id);
    state = BusinessState(
      businesses: updatedList,
      activeBusiness: created,
      isLoading: false,
      hasLoaded: true,
    );
    _resetBusinessScopedFilters();
    return created;
  }

  Future<BusinessModel> updateActiveBusiness({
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
    final active = state.activeBusiness;
    if (active == null) {
      throw StateError('No active business selected');
    }
    final updated = await ref.read(businessRepositoryProvider).updateBusiness(
          active.id,
          name: name,
          businessType: businessType,
          description: description,
          phone: phone,
          email: email,
          address: address,
          city: city,
          country: country,
          defaultCurrency: defaultCurrency,
          timezone: timezone,
          allowNegativeStock: allowNegativeStock,
        );
    final updatedList = state.businesses
        .map((b) => b.id == updated.id ? updated : b)
        .toList(growable: false);
    state = state.copyWith(businesses: updatedList, activeBusiness: updated);
    return updated;
  }

  Future<void> archiveActiveBusiness() async {
    final active = state.activeBusiness;
    if (active == null) return;
    await ref.read(businessRepositoryProvider).archiveBusiness(active.id);
    final remaining = state.businesses
        .where((b) => b.id != active.id)
        .toList(growable: false);
    final nextActive = remaining.length == 1 ? remaining.first : null;
    await ref
        .read(secureStorageProvider)
        .saveActiveBusinessId(nextActive?.id);
    state = BusinessState(
      businesses: remaining,
      activeBusiness: nextActive,
      isLoading: false,
      hasLoaded: true,
    );
    _resetBusinessScopedFilters();
  }

  void reset() {
    state = const BusinessState();
  }
}

final businessControllerProvider =
    NotifierProvider<BusinessController, BusinessState>(BusinessController.new);

final activeBusinessProvider = Provider<BusinessModel?>(
  (ref) => ref.watch(businessControllerProvider).activeBusiness,
);

final membershipsProvider =
    FutureProvider.autoDispose<List<MembershipModel>>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null || !biz.hasPermission('membership:read')) return const [];
  return ref.read(businessRepositoryProvider).listMemberships(biz.id);
});

final businessInvitationsProvider =
    FutureProvider.autoDispose<List<InvitationModel>>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null || !biz.hasPermission('membership:read')) return const [];
  return ref.read(businessRepositoryProvider).listBusinessInvitations(biz.id);
});

final businessAuditLogsProvider =
    FutureProvider.autoDispose<List<AuditLogModel>>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null || !biz.hasPermission('membership:read')) return const [];
  return ref.read(businessRepositoryProvider).listAuditLogs(biz.id);
});

final pendingInvitationsProvider =
    FutureProvider.autoDispose<List<InvitationModel>>((ref) async {
  return ref.read(businessRepositoryProvider).listMyPendingInvitations();
});

class TeamActions {
  TeamActions(this._ref);
  final Ref _ref;

  String get _businessId {
    final biz = _ref.read(activeBusinessProvider);
    if (biz == null) throw StateError('No active business selected');
    return biz.id;
  }

  Future<InvitationCreateResult> invite({
    required String email,
    required String roleCode,
    int expiresInDays = 7,
  }) async {
    final res = await _ref.read(businessRepositoryProvider).createInvitation(
          _businessId,
          email: email,
          roleCode: roleCode,
          expiresInDays: expiresInDays,
        );
    _invalidateTeam();
    return res;
  }

  Future<void> revokeInvitation(String invitationId) async {
    await _ref
        .read(businessRepositoryProvider)
        .revokeInvitation(_businessId, invitationId);
    _invalidateTeam();
  }

  Future<void> updateMembership(
    String membershipId, {
    String? roleCode,
    String? status,
  }) async {
    await _ref.read(businessRepositoryProvider).updateMembership(
          _businessId,
          membershipId,
          roleCode: roleCode,
          status: status,
        );
    _invalidateTeam();
  }

  Future<void> removeMembership(String membershipId) async {
    await _ref
        .read(businessRepositoryProvider)
        .removeMembership(_businessId, membershipId);
    _invalidateTeam();
  }

  Future<void> transferOwnership(String targetMembershipId) async {
    await _ref
        .read(businessRepositoryProvider)
        .transferOwnership(_businessId, targetMembershipId);
    await _ref.read(businessControllerProvider.notifier).loadBusinesses();
    _invalidateTeam();
  }

  Future<void> acceptInvitationById(String invitationId) async {
    await _ref
        .read(businessRepositoryProvider)
        .acceptInvitationById(invitationId);
    await _ref.read(businessControllerProvider.notifier).loadBusinesses();
    _ref.invalidate(pendingInvitationsProvider);
  }

  Future<void> acceptInvitationByToken(String inviteToken) async {
    await _ref
        .read(businessRepositoryProvider)
        .acceptInvitationByToken(inviteToken);
    await _ref.read(businessControllerProvider.notifier).loadBusinesses();
    _ref.invalidate(pendingInvitationsProvider);
  }

  void _invalidateTeam() {
    _ref.invalidate(membershipsProvider);
    _ref.invalidate(businessInvitationsProvider);
    _ref.invalidate(businessAuditLogsProvider);
  }
}

final teamActionsProvider = Provider<TeamActions>((ref) => TeamActions(ref));
