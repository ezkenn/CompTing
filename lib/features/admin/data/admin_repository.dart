import 'package:compting/core/utils/validators.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/transactions/data/transaction_repository.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminRepository {
  AdminRepository({required this.client});

  static const int pageSize = 20;

  final SupabaseClient client;

  // --- USER MANAGEMENT ---
  Future<PaginatedResult<UserProfile>> fetchUsersPage({
    String searchQuery = '',
    UserRole? roleFilter,
    int page = 0,
  }) async {
    final from = page * pageSize;
    final to = from + pageSize;

    try {
      var query = client
          .from('profiles')
          .select('id, full_name, email, role, is_active');
      if (roleFilter != null) {
        query = query.eq('role', roleFilter.dbValue);
      }
      final clean = AppValidators.sanitizePostgrestSearch(searchQuery);
      if (clean.isNotEmpty) {
        query = query.or('full_name.ilike.%$clean%,email.ilike.%$clean%');
      }
      final rows =
          await query.order('full_name', ascending: true).range(from, to)
              as List<dynamic>;
      final hasMore = rows.length > pageSize;
      final items = rows
          .take(pageSize)
          .map((e) => UserProfile.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    } on PostgrestException {
      var query = client.from('profiles').select('id, full_name, role');
      if (roleFilter != null) {
        query = query.eq('role', roleFilter.dbValue);
      }
      final clean = AppValidators.sanitizePostgrestSearch(searchQuery);
      if (clean.isNotEmpty) {
        query = query.ilike('full_name', '%$clean%');
      }
      final rows =
          await query.order('full_name', ascending: true).range(from, to)
              as List<dynamic>;
      final hasMore = rows.length > pageSize;
      final items = rows
          .take(pageSize)
          .map((e) => UserProfile.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    }
  }

  Future<void> updateUserRoleAndStatus({
    required String userId,
    required UserRole role,
    required bool isActive,
  }) async {
    try {
      await client.rpc(
        'rpc_admin_update_user_access',
        params: {
          'p_target_user_id': userId,
          'p_role': role.dbValue,
          'p_is_active': isActive,
        },
      );
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') {
        // Fallback jika RPC belum dijalankan di Supabase SQL Editor
        final updated = await client
            .from('profiles')
            .update({
              'role': role.dbValue,
              'is_active': isActive,
            })
            .eq('id', userId)
            .select('id');
        if ((updated as List<dynamic>).isEmpty) {
          throw const PostgrestException(
            message: 'Akses ditolak: tidak ada baris profil yang diperbarui.',
            code: '42501',
          );
        }
      } else {
        rethrow;
      }
    }
  }

  /// Mengganti kata sandi user lain secara aman melalui RPC server-side (`pgcrypto`).
  Future<void> resetUserPassword({
    required String userId,
    required String newPassword,
  }) async {
    await client.rpc(
      'rpc_admin_reset_user_password',
      params: {
        'p_target_user_id': userId,
        'p_new_password': newPassword,
      },
    );
  }

  // --- ACCOUNTS (Kas & Bank / Petty Cash) ---
  Future<void> upsertAccount({
    String? id,
    required String name,
    required AccountType type,
    String? accountNumber,
    required bool isPettyCash,
    required double balance,
  }) async {
    final payload = <String, dynamic>{
      'name': name.trim(),
      'type': type.dbValue,
      'account_number':
          accountNumber != null && accountNumber.trim().isNotEmpty
              ? accountNumber.trim()
              : null,
      'is_petty_cash': isPettyCash,
      'balance': balance,
    };

    try {
      if (id == null) {
        await client.from('accounts').insert(payload);
      } else {
        await client.from('accounts').update(payload).eq('id', id);
      }
    } on PostgrestException catch (e) {
      if (e.code == '42703') {
        final fallback = {
          'name': name.trim(),
          'type': type.dbValue,
          'balance': balance,
        };
        if (id == null) {
          await client.from('accounts').insert(fallback);
        } else {
          await client.from('accounts').update(fallback).eq('id', id);
        }
      } else {
        rethrow;
      }
    }
  }

  Future<void> deleteAccount(String id) async {
    await client.from('accounts').delete().eq('id', id);
  }

  // --- CATEGORIES ---
  Future<void> upsertCategory({
    String? id,
    required String name,
    required TransactionType type,
    required String costCenter,
    String? costCenterId,
  }) async {
    final payload = <String, dynamic>{
      'name': name.trim(),
      'type': type.dbValue,
      'cost_center': costCenter.trim().isEmpty ? 'Umum' : costCenter.trim(),
      if (costCenterId != null && !costCenterId.startsWith('default-'))
        'cost_center_id': costCenterId,
    };

    try {
      if (id == null) {
        await client.from('categories').insert(payload);
      } else {
        await client.from('categories').update(payload).eq('id', id);
      }
    } on PostgrestException catch (e) {
      if (e.code == '42703') {
        final fallback = {
          'name': name.trim(),
          'type': type.dbValue,
          'cost_center': costCenter.trim().isEmpty ? 'Umum' : costCenter.trim(),
        };
        if (id == null) {
          await client.from('categories').insert(fallback);
        } else {
          await client.from('categories').update(fallback).eq('id', id);
        }
      } else {
        rethrow;
      }
    }
  }

  Future<void> deleteCategory(String id) async {
    await client.from('categories').delete().eq('id', id);
  }

  // --- COST CENTERS ---
  Future<void> upsertCostCenter({
    String? id,
    required String code,
    required String name,
    String? description,
  }) async {
    final payload = {
      'code': code.trim().toUpperCase(),
      'name': name.trim(),
      'description': description != null && description.trim().isNotEmpty
          ? description.trim()
          : null,
    };
    if (id == null) {
      await client.from('cost_centers').insert(payload);
    } else {
      await client.from('cost_centers').update(payload).eq('id', id);
    }
  }

  Future<void> deleteCostCenter(String id) async {
    await client.from('cost_centers').delete().eq('id', id);
  }
}
