import 'package:compting/core/config/supabase_client.dart';
import 'package:compting/features/approvals/data/approval_repository.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/debts/presentation/providers/debt_provider.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final approvalRepositoryProvider = Provider<ApprovalRepository>((ref) {
  return ApprovalRepository(
    client: ref.watch(supabaseClientProvider),
  );
});

final approvalTransactionsProvider =
    FutureProvider<List<TransactionModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.watch(approvalRepositoryProvider).fetchAllForApproval(limit: 50);
});

final pendingApprovalsCountProvider = Provider<int>((ref) {
  final list = ref.watch(approvalTransactionsProvider).valueOrNull ?? const [];
  final trxCount =
      list.where((t) => t.status == TransactionStatus.pending).length;
  final debtCount =
      ref.watch(pendingDebtApprovalsProvider).valueOrNull?.length ?? 0;
  return trxCount + debtCount;
});

class ApprovalActionController extends StateNotifier<AsyncValue<void>> {
  ApprovalActionController(this._ref) : super(const AsyncValue.data(null));

  final Ref _ref;

  Future<bool> approve({
    required String transactionId,
    required double amount,
  }) async {
    final approver = _ref.read(currentUserProvider);
    if (approver == null) return false;

    state = const AsyncValue.loading();
    try {
      await _ref.read(approvalRepositoryProvider).approve(
            transactionId: transactionId,
            approver: approver,
            amount: amount,
          );
      _ref.invalidate(approvalTransactionsProvider);
      _ref.invalidate(transactionsProvider);
      _ref.invalidate(accountsProvider);
      _ref.invalidate(debtsProvider);
      _ref.invalidate(profitLossReportProvider);
      _ref.invalidate(cashFlowReportProvider);
      _ref.invalidate(taxSummaryReportProvider);
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> reject({
    required String transactionId,
    required String rejectionNote,
  }) async {
    final approver = _ref.read(currentUserProvider);
    if (approver == null) return false;

    state = const AsyncValue.loading();
    try {
      await _ref.read(approvalRepositoryProvider).reject(
            transactionId: transactionId,
            approver: approver,
            rejectionNote: rejectionNote,
          );
      _ref.invalidate(approvalTransactionsProvider);
      _ref.invalidate(transactionsProvider);
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }
}

final approvalActionProvider = StateNotifierProvider.autoDispose<
    ApprovalActionController, AsyncValue<void>>((ref) {
  return ApprovalActionController(ref);
});
