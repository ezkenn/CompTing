import 'package:compting/core/config/supabase_client.dart';
import 'package:compting/features/admin/data/admin_repository.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(client: ref.watch(supabaseClientProvider));
});

/// Menyimpan sub-tab aktif pada halaman Master Data (0: Kas & Bank, 1: Kategori, 2: Cost Center)
final masterDataTabIndexProvider = StateProvider<int>((ref) => 0);

class AdminActionController extends StateNotifier<AsyncValue<void>> {
  AdminActionController(this._ref) : super(const AsyncValue.data(null));

  final Ref _ref;

  Future<bool> updateUser({
    required String userId,
    required UserRole role,
    required bool isActive,
  }) async {
    if (mounted) state = const AsyncValue.loading();
    try {
      await _ref.read(adminRepositoryProvider).updateUserRoleAndStatus(
            userId: userId,
            role: role,
            isActive: isActive,
          );
      if (mounted) state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> resetUserPassword({
    required String userId,
    required String newPassword,
  }) async {
    if (mounted) state = const AsyncValue.loading();
    try {
      await _ref.read(adminRepositoryProvider).resetUserPassword(
            userId: userId,
            newPassword: newPassword,
          );
      if (mounted) state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> saveAccount({
    String? id,
    required String name,
    required AccountType type,
    String? accountNumber,
    required bool isPettyCash,
    required double balance,
  }) async {
    if (mounted) state = const AsyncValue.loading();
    try {
      await _ref.read(adminRepositoryProvider).upsertAccount(
            id: id,
            name: name,
            type: type,
            accountNumber: accountNumber,
            isPettyCash: isPettyCash,
            balance: balance,
          );
      _ref.invalidate(accountsProvider);
      if (mounted) state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> deleteAccount(String id) async {
    if (mounted) state = const AsyncValue.loading();
    try {
      await _ref.read(adminRepositoryProvider).deleteAccount(id);
      _ref.invalidate(accountsProvider);
      if (mounted) state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> saveCategory({
    String? id,
    required String name,
    required TransactionType type,
    required String costCenter,
    String? costCenterId,
  }) async {
    if (mounted) state = const AsyncValue.loading();
    try {
      await _ref.read(adminRepositoryProvider).upsertCategory(
            id: id,
            name: name,
            type: type,
            costCenter: costCenter,
            costCenterId: costCenterId,
          );
      _ref.invalidate(categoriesProvider);
      if (mounted) state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> deleteCategory(String id) async {
    if (mounted) state = const AsyncValue.loading();
    try {
      await _ref.read(adminRepositoryProvider).deleteCategory(id);
      _ref.invalidate(categoriesProvider);
      if (mounted) state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> saveCostCenter({
    String? id,
    required String code,
    required String name,
    String? description,
  }) async {
    if (mounted) state = const AsyncValue.loading();
    try {
      await _ref.read(adminRepositoryProvider).upsertCostCenter(
            id: id,
            code: code,
            name: name,
            description: description,
          );
      _ref.invalidate(costCentersProvider);
      if (mounted) state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> deleteCostCenter(String id) async {
    if (mounted) state = const AsyncValue.loading();
    try {
      await _ref.read(adminRepositoryProvider).deleteCostCenter(id);
      _ref.invalidate(costCentersProvider);
      if (mounted) state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }
}

final adminActionProvider =
    StateNotifierProvider<AdminActionController, AsyncValue<void>>((ref) {
  return AdminActionController(ref);
});
