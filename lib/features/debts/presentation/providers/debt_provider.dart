import 'dart:io';

import 'package:compting/core/config/supabase_client.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/debts/data/debt_repository.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final debtRepositoryProvider = Provider<DebtRepository>((ref) {
  return DebtRepository(
    client: ref.watch(supabaseClientProvider),
    receiptStorage: ref.watch(receiptStorageServiceProvider),
  );
});

final debtsProvider = FutureProvider<List<DebtModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.watch(debtRepositoryProvider).fetchDebts(limit: 50);
});

final pendingDebtApprovalsProvider =
    FutureProvider<List<DebtModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.watch(debtRepositoryProvider).fetchPendingPaymentApprovals();
});

class DebtActionController extends StateNotifier<AsyncValue<void>> {
  DebtActionController(this._ref) : super(const AsyncValue.data(null));

  final Ref _ref;

  Future<bool> create({
    required DebtType type,
    required String partyName,
    String? invoiceNumber,
    required double amount,
    required DateTime dueDate,
    String? notes,
    bool isReimbursement = false,
    bool reminderEnabled = true,
  }) async {
    final user = _ref.read(currentUserProvider);
    if (user == null) return false;

    state = const AsyncValue.loading();
    try {
      await _ref.read(debtRepositoryProvider).createDebt(
            actor: user,
            type: type,
            partyName: partyName,
            invoiceNumber: invoiceNumber,
            amount: amount,
            dueDate: dueDate,
            notes: notes,
            isReimbursement: isReimbursement,
            reminderEnabled: reminderEnabled,
          );
      _ref.invalidate(debtsProvider);
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> settle({
    required DebtModel debt,
    required String accountId,
    double? paymentAmount,
    File? proofFile,
  }) async {
    final user = _ref.read(currentUserProvider);
    if (user == null) return false;

    state = const AsyncValue.loading();
    try {
      await _ref.read(debtRepositoryProvider).settleDebt(
            debt: debt,
            accountId: accountId,
            actor: user,
            paymentAmount: paymentAmount,
            proofFile: proofFile,
          );
      _invalidateAfterDebtChange();
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> requestPaymentApproval({
    required DebtModel debt,
    required String accountId,
    required double paymentAmount,
    File? proofFile,
  }) async {
    final user = _ref.read(currentUserProvider);
    if (user == null) return false;

    state = const AsyncValue.loading();
    try {
      await _ref.read(debtRepositoryProvider).requestDebtPaymentApproval(
            debt: debt,
            accountId: accountId,
            actor: user,
            paymentAmount: paymentAmount,
            proofFile: proofFile,
          );
      _ref.invalidate(debtsProvider);
      _ref.invalidate(pendingDebtApprovalsProvider);
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> decidePaymentApproval({
    required String debtId,
    required bool approve,
  }) async {
    state = const AsyncValue.loading();
    try {
      await _ref.read(debtRepositoryProvider).decideDebtPaymentApproval(
            debtId: debtId,
            approve: approve,
          );
      _invalidateAfterDebtChange();
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  void _invalidateAfterDebtChange() {
    _ref.invalidate(debtsProvider);
    _ref.invalidate(pendingDebtApprovalsProvider);
    _ref.invalidate(accountsProvider);
    _ref.invalidate(transactionsProvider);
    _ref.invalidate(profitLossReportProvider);
    _ref.invalidate(cashFlowReportProvider);
  }
}

final debtActionProvider =
    StateNotifierProvider.autoDispose<DebtActionController, AsyncValue<void>>(
        (ref) {
  return DebtActionController(ref);
});
