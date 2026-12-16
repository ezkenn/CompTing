import 'package:compting/core/utils/validators.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/transactions/data/transaction_repository.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ApprovalSummaryCounts {
  const ApprovalSummaryCounts({
    required this.pending,
    required this.approved,
    required this.rejected,
  });

  final int pending;
  final int approved;
  final int rejected;
}

class ApprovalRepository {
  ApprovalRepository({required this.client});

  static const int pageSize = 15;
  static const double financeRoutineApprovalLimit = 5000000;

  final SupabaseClient client;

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

  Future<List<TransactionModel>> fetchAllForApproval({int limit = 50}) async {
    try {
      List<dynamic> rows;
      try {
        rows = await client
            .from('transactions')
            .select(_fullSelect)
            .order('created_at', ascending: false)
            .limit(limit) as List<dynamic>;
      } on PostgrestException catch (e) {
        if (TransactionRepository.isCostCentersSelectError(e)) {
          rows = await client
              .from('transactions')
              .select(_fullSelectWithoutCostCenters)
              .order('created_at', ascending: false)
              .limit(limit) as List<dynamic>;
        } else {
          rethrow;
        }
      }
      return rows
          .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } on PostgrestException {
      final rows = await client
          .from('transactions')
          .select(_legacySelect)
          .order('created_at', ascending: false)
          .limit(limit);
      return (rows as List<dynamic>)
          .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
  }

  Future<PaginatedResult<TransactionModel>> fetchApprovalPage({
    required bool pendingOnly,
    String searchQuery = '',
    TransactionType? typeFilter,
    FundingSource? fundingSourceFilter,
    int page = 0,
  }) async {
    final from = page * pageSize;
    final to = from + pageSize;

    try {
      List<dynamic> rows;
      try {
        rows = await _queryApprovalPage(
          selectClause: _fullSelect,
          pendingOnly: pendingOnly,
          searchQuery: searchQuery,
          typeFilter: typeFilter,
          fundingSourceFilter: fundingSourceFilter,
          from: from,
          to: to,
          useExtended: true,
        );
      } on PostgrestException catch (e) {
        if (TransactionRepository.isCostCentersSelectError(e)) {
          rows = await _queryApprovalPage(
            selectClause: _fullSelectWithoutCostCenters,
            pendingOnly: pendingOnly,
            searchQuery: searchQuery,
            typeFilter: typeFilter,
            fundingSourceFilter: fundingSourceFilter,
            from: from,
            to: to,
            useExtended: true,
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
      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    } on PostgrestException {
      final rows = await _queryApprovalPage(
        selectClause: _legacySelect,
        pendingOnly: pendingOnly,
        searchQuery: searchQuery,
        typeFilter: typeFilter,
        fundingSourceFilter: null,
        from: from,
        to: to,
        useExtended: false,
      );
      final hasMore = rows.length > pageSize;
      final items = rows
          .take(pageSize)
          .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    }
  }

  Future<List<dynamic>> _queryApprovalPage({
    required String selectClause,
    required bool pendingOnly,
    required String searchQuery,
    required TransactionType? typeFilter,
    required FundingSource? fundingSourceFilter,
    required int from,
    required int to,
    required bool useExtended,
  }) async {
    var query = client.from('transactions').select(selectClause);
    if (pendingOnly) {
      query = query.eq('status', TransactionStatus.pending.dbValue);
    } else {
      query = query.neq('status', TransactionStatus.pending.dbValue);
    }
    if (typeFilter != null) {
      query = query.eq('type', typeFilter.dbValue);
    }
    if (useExtended && fundingSourceFilter != null) {
      query = query.eq('funding_source', fundingSourceFilter.dbValue);
    }
    final clean = AppValidators.sanitizePostgrestSearch(searchQuery);
    if (clean.isNotEmpty) {
      if (useExtended) {
        query = query.or(
          'description.ilike.%$clean%,transaction_code.ilike.%$clean%',
        );
      } else {
        query = query.ilike('description', '%$clean%');
      }
    }

    final rows =
        await query.order('created_at', ascending: false).range(from, to);
    return rows as List<dynamic>;
  }

  Future<void> approve({
    required String transactionId,
    required UserProfile approver,
    required double amount,
  }) async {
    if (approver.role == UserRole.finance &&
        amount > financeRoutineApprovalLimit) {
      throw ArgumentError(
        'Transaksi di atas Rp 5.000.000 memerlukan persetujuan Manager.',
      );
    }
    await client.from('transactions').update({
      'status': TransactionStatus.approved.dbValue,
    }).eq('id', transactionId);
  }

  Future<void> reject({
    required String transactionId,
    required UserProfile approver,
    required String rejectionNote,
  }) async {
    final cleanedNote = rejectionNote.trim();
    if (cleanedNote.isEmpty) {
      throw ArgumentError('Alasan penolakan tidak boleh kosong.');
    }

    await client.from('transactions').update({
      'status': TransactionStatus.rejected.dbValue,
      'rejection_note': cleanedNote,
    }).eq('id', transactionId);
  }
}
