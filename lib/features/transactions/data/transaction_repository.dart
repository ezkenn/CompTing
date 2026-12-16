import 'dart:io';

import 'package:compting/core/services/offline_sync_service.dart';
import 'package:compting/core/services/receipt_storage_service.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/utils/validators.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/cost_center_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PaginatedResult<T> {
  const PaginatedResult({
    required this.items,
    required this.hasMore,
    required this.page,
  });

  final List<T> items;
  final bool hasMore;
  final int page;
}

class TransactionFilter {
  const TransactionFilter({
    this.status,
    this.type,
    this.fundingSource,
    this.searchQuery = '',
    this.startDate,
    this.endDate,
  });

  final TransactionStatus? status;
  final TransactionType? type;
  final FundingSource? fundingSource;
  final String searchQuery;
  final DateTime? startDate;
  final DateTime? endDate;

  TransactionFilter copyWith({
    TransactionStatus? Function()? status,
    TransactionType? Function()? type,
    FundingSource? Function()? fundingSource,
    String? searchQuery,
    DateTime? Function()? startDate,
    DateTime? Function()? endDate,
  }) {
    return TransactionFilter(
      status: status != null ? status() : this.status,
      type: type != null ? type() : this.type,
      fundingSource:
          fundingSource != null ? fundingSource() : this.fundingSource,
      searchQuery: searchQuery ?? this.searchQuery,
      startDate: startDate != null ? startDate() : this.startDate,
      endDate: endDate != null ? endDate() : this.endDate,
    );
  }
}

class TransactionRepository {
  TransactionRepository({
    required this.client,
    required this.receiptStorage,
    OfflineCacheStorage? cache,
  }) : _cache = cache ?? OfflineCacheStorage();

  static const int defaultPageSize = 15;

  final SupabaseClient client;
  final ReceiptStorageService receiptStorage;
  final OfflineCacheStorage _cache;

  static const String _fullSelect = '''
    id, transaction_code, user_id, account_id, category_id, cost_center_id,
    type, amount, base_amount, is_ppn, ppn_rate, ppn_amount,
    is_pph, pph_rate, pph_amount, funding_source, reimbursement_status,
    transaction_date, description, receipt_url, status, rejection_note,
    resubmitted_count, approved_by, approved_at, created_at,
    profiles!transactions_user_id_fkey(full_name),
    accounts(name),
    categories(name, cost_center),
    cost_centers(name)
  ''';

  static const String _fullSelectWithoutCostCenters = '''
    id, transaction_code, user_id, account_id, category_id, cost_center_id,
    type, amount, base_amount, is_ppn, ppn_rate, ppn_amount,
    is_pph, pph_rate, pph_amount, funding_source, reimbursement_status,
    transaction_date, description, receipt_url, status, rejection_note,
    resubmitted_count, approved_by, approved_at, created_at,
    profiles!transactions_user_id_fkey(full_name),
    accounts(name),
    categories(name, cost_center)
  ''';

  static const String _legacySelect = '''
    id, user_id, account_id, category_id, type, amount, description,
    receipt_url, status, rejection_note, approved_by, created_at,
    profiles!transactions_user_id_fkey(full_name),
    accounts(name),
    categories(name, cost_center)
  ''';

  static bool isCostCentersSelectError(PostgrestException e) {
    final msg = e.message.toLowerCase();
    final details = (e.details?.toString() ?? '').toLowerCase();
    final hint = (e.hint?.toString() ?? '').toLowerCase();
    final mentionsCostCenters = msg.contains('cost_centers') ||
        details.contains('cost_centers') ||
        hint.contains('cost_centers');
    if (!mentionsCostCenters) return false;
    return e.code == '42501' ||
        e.code == '42P01' ||
        e.code == 'PGRST200' ||
        e.code == 'PGRST205';
  }

  Future<List<AccountModel>> fetchAccounts({
    required UserProfile currentUser,
  }) async {
    try {
      List<AccountModel> accounts;
      if (currentUser.canViewBalances) {
        try {
          final rows = await client
              .from('accounts')
              .select('id, name, type, account_number, is_petty_cash, balance')
              .order('is_petty_cash', ascending: false)
              .order('name');
          accounts = (rows as List<dynamic>)
              .map((e) => AccountModel.fromJson(e as Map<String, dynamic>))
              .toList();
        } on PostgrestException {
          final rows = await client
              .from('accounts')
              .select('id, name, type, balance')
              .order('name');
          accounts = (rows as List<dynamic>)
              .map((e) => AccountModel.fromJson(e as Map<String, dynamic>))
              .toList();
        }
      } else {
        // Staf hanya menerima pilihan akun tanpa saldo perusahaan
        final rows =
            await client.rpc('rpc_list_account_options') as List<dynamic>;
        accounts = rows
            .map((e) => AccountModel.fromJson({
                  ...(e as Map<String, dynamic>),
                  'balance': 0,
                }))
            .toList();
      }
      await _cache.cacheAccounts(accounts);
      return accounts;
    } catch (e) {
      if (AppErrorMapper.isNetworkError(e)) {
        final cached = await _cache.loadCachedAccounts();
        if (cached.isNotEmpty) return cached;
      }
      rethrow;
    }
  }

  Future<List<CategoryModel>> fetchCategories() async {
    try {
      List<CategoryModel> categories;
      try {
        final rows = await client
            .from('categories')
            .select('id, name, type, cost_center, cost_center_id')
            .order('name');
        categories = (rows as List<dynamic>)
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } on PostgrestException {
        final rows = await client
            .from('categories')
            .select('id, name, type, cost_center')
            .order('name');
        categories = (rows as List<dynamic>)
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      await _cache.cacheCategories(categories);
      return categories;
    } catch (e) {
      if (AppErrorMapper.isNetworkError(e)) {
        final cached = await _cache.loadCachedCategories();
        if (cached.isNotEmpty) return cached;
      }
      rethrow;
    }
  }

  Future<List<CostCenterModel>> fetchCostCenters() async {
    try {
      final rows = await client
          .from('cost_centers')
          .select('id, code, name, description')
          .order('name');
      final list = (rows as List<dynamic>)
          .map((e) => CostCenterModel.fromJson(e as Map<String, dynamic>))
          .toList();
      await _cache.cacheCostCenters(list);
      return list;
    } on PostgrestException {
      return const [
        CostCenterModel(id: 'default-umm', code: 'UMM', name: 'Umum'),
      ];
    } catch (e) {
      if (AppErrorMapper.isNetworkError(e)) {
        final cached = await _cache.loadCachedCostCenters();
        if (cached.isNotEmpty) return cached;
      }
      return const [
        CostCenterModel(id: 'default-umm', code: 'UMM', name: 'Umum'),
      ];
    }
  }

  Future<PaginatedResult<TransactionModel>> fetchTransactionsPage({
    required UserProfile currentUser,
    TransactionFilter filter = const TransactionFilter(),
    int page = 0,
    int pageSize = defaultPageSize,
    bool onlyOwnForStaff = true,
  }) async {
    final from = page * pageSize;
    final to = from + pageSize; // fetch +1 to detect hasMore

    try {
      List<dynamic> rows;
      try {
        rows = await _executeTransactionsQuery(
          selectClause: _fullSelect,
          currentUser: currentUser,
          filter: filter,
          from: from,
          to: to,
          onlyOwnForStaff: onlyOwnForStaff,
          useExtendedColumns: true,
        );
      } on PostgrestException catch (e) {
        if (isCostCentersSelectError(e)) {
          rows = await _executeTransactionsQuery(
            selectClause: _fullSelectWithoutCostCenters,
            currentUser: currentUser,
            filter: filter,
            from: from,
            to: to,
            onlyOwnForStaff: onlyOwnForStaff,
            useExtendedColumns: true,
          );
        } else {
          rethrow;
        }
      }

      final hasMore = rows.length > pageSize;
      final items = rows
          .take(pageSize)
          .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();

      if (page == 0 &&
          filter.searchQuery.isEmpty &&
          filter.status == null &&
          filter.type == null &&
          filter.fundingSource == null) {
        await _cache.cacheTransactions(currentUser.id, items);
      }

      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    } on PostgrestException {
      final rows = await _executeTransactionsQuery(
        selectClause: _legacySelect,
        currentUser: currentUser,
        filter: filter,
        from: from,
        to: to,
        onlyOwnForStaff: onlyOwnForStaff,
        useExtendedColumns: false,
      );
      final hasMore = rows.length > pageSize;
      final items = rows
          .take(pageSize)
          .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();

      if (page == 0 &&
          filter.searchQuery.isEmpty &&
          filter.status == null &&
          filter.type == null &&
          filter.fundingSource == null) {
        await _cache.cacheTransactions(currentUser.id, items);
      }

      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    } catch (e) {
      if (AppErrorMapper.isNetworkError(e) && page == 0) {
        final cached = await _cache.loadCachedTransactions(currentUser.id);
        return PaginatedResult(items: cached, hasMore: false, page: 0);
      }
      rethrow;
    }
  }

  Future<List<dynamic>> _executeTransactionsQuery({
    required String selectClause,
    required UserProfile currentUser,
    required TransactionFilter filter,
    required int from,
    required int to,
    required bool onlyOwnForStaff,
    required bool useExtendedColumns,
  }) async {
    var query = client.from('transactions').select(selectClause);

    if (onlyOwnForStaff && currentUser.role == UserRole.staf) {
      query = query.eq('user_id', currentUser.id);
    }
    if (filter.status != null) {
      query = query.eq('status', filter.status!.dbValue);
    }
    if (filter.type != null) {
      query = query.eq('type', filter.type!.dbValue);
    }
    if (useExtendedColumns && filter.fundingSource != null) {
      query = query.eq('funding_source', filter.fundingSource!.dbValue);
    }
    if (filter.startDate != null) {
      query = query.gte('created_at', filter.startDate!.toIso8601String());
    }
    if (filter.endDate != null) {
      final endInclusive = DateTime(
        filter.endDate!.year,
        filter.endDate!.month,
        filter.endDate!.day,
        23,
        59,
        59,
      );
      query = query.lte('created_at', endInclusive.toIso8601String());
    }
    final cleanSearch =
        AppValidators.sanitizePostgrestSearch(filter.searchQuery);
    if (cleanSearch.isNotEmpty) {
      if (useExtendedColumns) {
        query = query.or(
          'description.ilike.%$cleanSearch%,transaction_code.ilike.%$cleanSearch%',
        );
      } else {
        query = query.ilike('description', '%$cleanSearch%');
      }
    }

    final result = await query
        .order('created_at', ascending: false)
        .range(from, to);
    return result as List<dynamic>;
  }

  /// Ringkasan cepat untuk dashboard (batas 50 terbaru agar hemat loading).
  Future<List<TransactionModel>> fetchRecentTransactions({
    required UserProfile currentUser,
    int limit = 30,
  }) async {
    final page = await fetchTransactionsPage(
      currentUser: currentUser,
      page: 0,
      pageSize: limit,
    );
    return page.items;
  }

  Future<TransactionModel> createTransaction({
    required UserProfile actor,
    required String accountId,
    required String categoryId,
    String? costCenterId,
    required TransactionType type,
    required double amount,
    required double baseAmount,
    required bool isPpn,
    required double ppnRate,
    required double ppnAmount,
    required bool isPph,
    required double pphRate,
    required double pphAmount,
    required FundingSource fundingSource,
    required DateTime transactionDate,
    required String description,
    File? receiptFile,
  }) async {
    String? receiptUrl;
    if (receiptFile != null) {
      receiptUrl = await receiptStorage.uploadReceipt(
        file: receiptFile,
        userId: actor.id,
      );
    }

    final payload = <String, dynamic>{
      'user_id': actor.id,
      'account_id': accountId,
      'category_id': categoryId,
      if (costCenterId != null && !costCenterId.startsWith('default-'))
        'cost_center_id': costCenterId,
      'type': type.dbValue,
      'amount': amount,
      'base_amount': baseAmount,
      'is_ppn': isPpn,
      'ppn_rate': ppnRate,
      'ppn_amount': ppnAmount,
      'is_pph': isPph,
      'pph_rate': pphRate,
      'pph_amount': pphAmount,
      'funding_source': fundingSource.dbValue,
      if (fundingSource == FundingSource.reimbursement)
        'reimbursement_status': 'unpaid',
      'transaction_date': transactionDate.toIso8601String().split('T').first,
      'description': description,
      'receipt_url': receiptUrl,
      'status': TransactionStatus.pending.dbValue,
    };

    try {
      final inserted = await client
          .from('transactions')
          .insert(payload)
          .select(_fullSelect)
          .single();
      return TransactionModel.fromJson(inserted);
    } on PostgrestException catch (e) {
      if (isCostCentersSelectError(e)) {
        try {
          final inserted = await client
              .from('transactions')
              .insert(payload)
              .select(_fullSelectWithoutCostCenters)
              .single();
          return TransactionModel.fromJson(inserted);
        } on PostgrestException catch (fallbackErr) {
          if (fallbackErr.code != '42703') rethrow;
          return _insertLegacyTransaction(
            actor: actor,
            accountId: accountId,
            categoryId: categoryId,
            type: type,
            amount: amount,
            description: description,
            receiptUrl: receiptUrl,
          );
        }
      }
      if (e.code == '42703') {
        // Fallback jika kolom migrasi belum diterapkan di database
        return _insertLegacyTransaction(
          actor: actor,
          accountId: accountId,
          categoryId: categoryId,
          type: type,
          amount: amount,
          description: description,
          receiptUrl: receiptUrl,
        );
      }
      rethrow;
    }
  }

  Future<TransactionModel> _insertLegacyTransaction({
    required UserProfile actor,
    required String accountId,
    required String categoryId,
    required TransactionType type,
    required double amount,
    required String description,
    String? receiptUrl,
  }) async {
    final inserted = await client
        .from('transactions')
        .insert({
          'user_id': actor.id,
          'account_id': accountId,
          'category_id': categoryId,
          'type': type.dbValue,
          'amount': amount,
          'description': description,
          'receipt_url': receiptUrl,
          'status': TransactionStatus.pending.dbValue,
        })
        .select(_legacySelect)
        .single();
    return TransactionModel.fromJson(inserted);
  }

  /// Fitur Resubmit (Ajukan Ulang) & Edit oleh Finance:
  /// Mengubah data transaksi yang ditolak (atau pending oleh Finance) lalu mengajukannya kembali.
  Future<TransactionModel> resubmitOrUpdateTransaction({
    required String transactionId,
    required UserProfile actor,
    required String accountId,
    required String categoryId,
    String? costCenterId,
    required TransactionType type,
    required double amount,
    required double baseAmount,
    required bool isPpn,
    required double ppnRate,
    required double ppnAmount,
    required bool isPph,
    required double pphRate,
    required double pphAmount,
    required FundingSource fundingSource,
    required DateTime transactionDate,
    required String description,
    File? newReceiptFile,
    String? existingReceiptUrl,
  }) async {
    String? receiptUrl = existingReceiptUrl;
    if (newReceiptFile != null) {
      receiptUrl = await receiptStorage.uploadReceipt(
        file: newReceiptFile,
        userId: actor.id,
      );
    }

    final payload = <String, dynamic>{
      'account_id': accountId,
      'category_id': categoryId,
      if (costCenterId != null && !costCenterId.startsWith('default-'))
        'cost_center_id': costCenterId,
      'type': type.dbValue,
      'amount': amount,
      'base_amount': baseAmount,
      'is_ppn': isPpn,
      'ppn_rate': ppnRate,
      'ppn_amount': ppnAmount,
      'is_pph': isPph,
      'pph_rate': pphRate,
      'pph_amount': pphAmount,
      'funding_source': fundingSource.dbValue,
      'reimbursement_status':
          fundingSource == FundingSource.reimbursement ? 'unpaid' : null,
      'transaction_date': transactionDate.toIso8601String().split('T').first,
      'description': description,
      'receipt_url': receiptUrl,
      'status': TransactionStatus.pending.dbValue,
      'rejection_note': null,
    };

    try {
      final updated = await client
          .from('transactions')
          .update(payload)
          .eq('id', transactionId)
          .select(_fullSelect)
          .single();
      return TransactionModel.fromJson(updated);
    } on PostgrestException catch (e) {
      if (isCostCentersSelectError(e)) {
        try {
          final updated = await client
              .from('transactions')
              .update(payload)
              .eq('id', transactionId)
              .select(_fullSelectWithoutCostCenters)
              .single();
          return TransactionModel.fromJson(updated);
        } on PostgrestException catch (fallbackErr) {
          if (fallbackErr.code != '42703') rethrow;
          return _updateLegacyTransaction(
            transactionId: transactionId,
            accountId: accountId,
            categoryId: categoryId,
            type: type,
            amount: amount,
            description: description,
            receiptUrl: receiptUrl,
          );
        }
      }
      if (e.code == '42703') {
        return _updateLegacyTransaction(
          transactionId: transactionId,
          accountId: accountId,
          categoryId: categoryId,
          type: type,
          amount: amount,
          description: description,
          receiptUrl: receiptUrl,
        );
      }
      rethrow;
    }
  }

  Future<TransactionModel> _updateLegacyTransaction({
    required String transactionId,
    required String accountId,
    required String categoryId,
    required TransactionType type,
    required double amount,
    required String description,
    String? receiptUrl,
  }) async {
    final updated = await client
        .from('transactions')
        .update({
          'account_id': accountId,
          'category_id': categoryId,
          'type': type.dbValue,
          'amount': amount,
          'description': description,
          'receipt_url': receiptUrl,
          'status': TransactionStatus.pending.dbValue,
          'rejection_note': null,
        })
        .eq('id', transactionId)
        .select(_legacySelect)
        .single();
    return TransactionModel.fromJson(updated);
  }

  Future<void> deleteTransaction(String transactionId) async {
    await client.from('transactions').delete().eq('id', transactionId);
  }
}
