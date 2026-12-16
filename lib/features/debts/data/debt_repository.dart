import 'dart:io';

import 'package:compting/core/services/notification_service.dart';
import 'package:compting/core/services/receipt_storage_service.dart';
import 'package:compting/core/utils/validators.dart';
import 'package:compting/features/approvals/data/approval_repository.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/transactions/data/transaction_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum DebtTabFilter {
  piutang('Piutang'),
  utang('Utang'),
  reimbursement('Reimburse');

  const DebtTabFilter(this.label);
  final String label;
}

class DebtRepository {
  DebtRepository({
    required this.client,
    ReceiptStorageService? receiptStorage,
  }) : _receiptStorage =
            receiptStorage ?? ReceiptStorageService(client: client);

  static const int pageSize = 15;
  static const double financeDirectPaymentLimit =
      ApprovalRepository.financeRoutineApprovalLimit;

  static bool requiresManagerApproval({
    required DebtModel debt,
    required UserProfile actor,
    required double paymentAmount,
  }) {
    return debt.type == DebtType.utang &&
        actor.role == UserRole.finance &&
        paymentAmount > financeDirectPaymentLimit;
  }

  final SupabaseClient client;
  final ReceiptStorageService _receiptStorage;

  static const String _fullSelect =
      'id, type, party_name, invoice_number, amount, paid_amount, due_date, '
      'status, notes, is_reimbursement, employee_id, created_by, '
      'payment_proof_url, approval_status, requested_account_id, '
      'requested_payment_amount, linked_transaction_id';

  static const String _legacySelect =
      'id, type, party_name, amount, due_date, status, notes, created_by, linked_transaction_id';

  Future<List<DebtModel>> fetchDebts({int limit = 50}) async {
    try {
      final rows = await client
          .from('debts_receivables')
          .select(_fullSelect)
          .order('due_date', ascending: true)
          .limit(limit);
      return (rows as List<dynamic>)
          .map((e) => DebtModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } on PostgrestException {
      final rows = await client
          .from('debts_receivables')
          .select(_legacySelect)
          .order('due_date', ascending: true)
          .limit(limit);
      return (rows as List<dynamic>)
          .map((e) => DebtModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
  }

  Future<PaginatedResult<DebtModel>> fetchDebtsPage({
    required DebtTabFilter tabFilter,
    String? statusFilter, // null = active (unpaid/partial), 'paid' = paid, 'all' = all
    String searchQuery = '',
    UserProfile? onlyForEmployee,
    int page = 0,
  }) async {
    final from = page * pageSize;
    final to = from + pageSize;

    try {
      var query = client.from('debts_receivables').select(_fullSelect);

      switch (tabFilter) {
        case DebtTabFilter.piutang:
          query = query.eq('type', DebtType.piutang.dbValue);
          break;
        case DebtTabFilter.utang:
          query = query
              .eq('type', DebtType.utang.dbValue)
              .eq('is_reimbursement', false);
          break;
        case DebtTabFilter.reimbursement:
          query = query.eq('is_reimbursement', true);
          break;
      }

      final clean = AppValidators.sanitizePostgrestSearch(searchQuery);

      if (onlyForEmployee != null && clean.isEmpty) {
        query = query.or(
          'employee_id.eq.${onlyForEmployee.id},created_by.eq.${onlyForEmployee.id}',
        );
      } else if (onlyForEmployee == null && clean.isNotEmpty) {
        query = query.or(
          'party_name.ilike.%$clean%,invoice_number.ilike.%$clean%,notes.ilike.%$clean%',
        );
      } else if (onlyForEmployee != null && clean.isNotEmpty) {
        // Gabungkan ownership + search dalam satu PostgREST filter agar tidak saling menimpa
        final uid = onlyForEmployee.id;
        query = query.or(
          'and(employee_id.eq.$uid,party_name.ilike.%$clean%),'
          'and(employee_id.eq.$uid,invoice_number.ilike.%$clean%),'
          'and(employee_id.eq.$uid,notes.ilike.%$clean%),'
          'and(created_by.eq.$uid,party_name.ilike.%$clean%),'
          'and(created_by.eq.$uid,invoice_number.ilike.%$clean%),'
          'and(created_by.eq.$uid,notes.ilike.%$clean%)',
        );
      }

      if (statusFilter == 'paid') {
        query = query.eq('status', DebtStatus.paid.dbValue);
      } else if (statusFilter == 'active') {
        query = query.neq('status', DebtStatus.paid.dbValue);
      } else if (statusFilter == 'overdue') {
        final today = DateTime.now().toIso8601String().split('T').first;
        query = query
            .neq('status', DebtStatus.paid.dbValue)
            .lt('due_date', today);
      }

      final rows =
          await query.order('due_date', ascending: true).range(from, to)
              as List<dynamic>;
      final hasMore = rows.length > pageSize;
      final items = rows
          .take(pageSize)
          .map((e) => DebtModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    } on PostgrestException {
      // Legacy fallback
      var query = client.from('debts_receivables').select(_legacySelect);
      if (tabFilter == DebtTabFilter.piutang) {
        query = query.eq('type', DebtType.piutang.dbValue);
      } else {
        query = query.eq('type', DebtType.utang.dbValue);
      }
      if (statusFilter == 'paid') {
        query = query.eq('status', 'paid');
      } else if (statusFilter == 'active') {
        query = query.neq('status', 'paid');
      }
      final clean = AppValidators.sanitizePostgrestSearch(searchQuery);
      if (onlyForEmployee != null) {
        query = query.eq('created_by', onlyForEmployee.id);
      }
      if (clean.isNotEmpty) {
        query = query.ilike('party_name', '%$clean%');
      }
      final rows =
          await query.order('due_date', ascending: true).range(from, to)
              as List<dynamic>;
      final hasMore = rows.length > pageSize;
      final items = rows
          .take(pageSize)
          .map((e) => DebtModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    }
  }

  Future<List<DebtModel>> fetchPendingPaymentApprovals() async {
    try {
      final rows = await client
          .from('debts_receivables')
          .select(_fullSelect)
          .eq('approval_status', DebtApprovalStatus.pending.dbValue)
          .order('due_date', ascending: true);
      return (rows as List<dynamic>)
          .map((e) => DebtModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } on PostgrestException {
      return const [];
    }
  }

  Future<DebtModel> createDebt({
    required UserProfile actor,
    required DebtType type,
    required String partyName,
    String? invoiceNumber,
    required double amount,
    required DateTime dueDate,
    String? notes,
    bool isReimbursement = false,
    bool reminderEnabled = true,
  }) async {
    final payload = <String, dynamic>{
      'type': type.dbValue,
      'party_name': partyName,
      if (invoiceNumber != null && invoiceNumber.isNotEmpty)
        'invoice_number': invoiceNumber,
      'amount': amount,
      'paid_amount': 0,
      'due_date': dueDate.toIso8601String().split('T').first,
      'status': DebtStatus.unpaid.dbValue,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
      'is_reimbursement': isReimbursement,
      if (isReimbursement) 'employee_id': actor.id,
      'created_by': actor.id,
    };

    Map<String, dynamic> row;
    try {
      row = await client
          .from('debts_receivables')
          .insert(payload)
          .select()
          .single();
    } on PostgrestException catch (e) {
      if (e.code == '42703') {
        row = await client
            .from('debts_receivables')
            .insert({
              'type': type.dbValue,
              'party_name': partyName,
              'amount': amount,
              'due_date': dueDate.toIso8601String().split('T').first,
              'status': DebtStatus.unpaid.dbValue,
              if (notes != null && notes.isNotEmpty) 'notes': notes,
              'created_by': actor.id,
            })
            .select()
            .single();
      } else {
        rethrow;
      }
    }

    final created = DebtModel.fromJson(row).copyWith(
      reminderEnabled: reminderEnabled,
    );

    if (reminderEnabled) {
      await NotificationService.instance.scheduleDebtReminder(created);
    }

    return created;
  }

  Future<void> settleDebt({
    required DebtModel debt,
    required String accountId,
    required UserProfile actor,
    double? paymentAmount,
    File? proofFile,
  }) async {
    final effectiveAmount = paymentAmount ?? debt.remainingAmount;
    if (requiresManagerApproval(
      debt: debt,
      actor: actor,
      paymentAmount: effectiveAmount,
    )) {
      throw ArgumentError(
        'Pembayaran utang di atas Rp 5.000.000 memerlukan persetujuan Manager.',
      );
    }

    String? proofUrl;
    if (proofFile != null) {
      proofUrl = await _receiptStorage.uploadReceipt(
        file: proofFile,
        userId: actor.id,
      );
    }

    try {
      await client.rpc(
        'rpc_settle_debt',
        params: {
          'p_debt_id': debt.id,
          'p_account_id': accountId,
          'p_payment_amount': effectiveAmount,
          'p_payment_proof_url': proofUrl,
        },
      );
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
      // Fallback ke signature lama (2 parameter) hanya jika RPC 4-param belum ada
      await client.rpc(
        'rpc_settle_debt',
        params: {
          'p_debt_id': debt.id,
          'p_account_id': accountId,
        },
      );
    }

    final paidTotal = debt.paidAmount + effectiveAmount;
    if (paidTotal >= debt.amount) {
      await NotificationService.instance.cancelDebtReminder(debt);
    }
  }

  Future<void> requestDebtPaymentApproval({
    required DebtModel debt,
    required String accountId,
    required UserProfile actor,
    required double paymentAmount,
    File? proofFile,
  }) async {
    String? proofUrl;
    if (proofFile != null) {
      proofUrl = await _receiptStorage.uploadReceipt(
        file: proofFile,
        userId: actor.id,
      );
    }

    await client.rpc(
      'rpc_request_debt_payment',
      params: {
        'p_debt_id': debt.id,
        'p_account_id': accountId,
        'p_payment_amount': paymentAmount,
        'p_payment_proof_url': proofUrl,
      },
    );
  }

  Future<void> decideDebtPaymentApproval({
    required String debtId,
    required bool approve,
  }) async {
    await client.rpc(
      'rpc_decide_debt_payment',
      params: {
        'p_debt_id': debtId,
        'p_approve': approve,
      },
    );
  }
}
