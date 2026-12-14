import 'dart:io';

import 'package:compting/core/config/supabase_client.dart';
import 'package:compting/core/services/offline_sync_provider.dart';
import 'package:compting/core/services/receipt_storage_service.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/transactions/data/transaction_repository.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/cost_center_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final receiptStorageServiceProvider = Provider<ReceiptStorageService>((ref) {
  return ReceiptStorageService(client: ref.watch(supabaseClientProvider));
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository(
    client: ref.watch(supabaseClientProvider),
    receiptStorage: ref.watch(receiptStorageServiceProvider),
  );
});

final accountsProvider = FutureProvider<List<AccountModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref
      .watch(transactionRepositoryProvider)
      .fetchAccounts(currentUser: user);
});

final categoriesProvider = FutureProvider<List<CategoryModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.watch(transactionRepositoryProvider).fetchCategories();
});

final costCentersProvider = FutureProvider<List<CostCenterModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.watch(transactionRepositoryProvider).fetchCostCenters();
});

/// Ringkasan transaksi terbaru (30 terbaru) untuk dashboard agar hemat bandwidth.
final transactionsProvider = FutureProvider<List<TransactionModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  final remote = await ref
      .watch(transactionRepositoryProvider)
      .fetchRecentTransactions(currentUser: user, limit: 30);

  final offlineQueue = ref
      .watch(offlineSyncProvider)
      .queue
      .where((e) => e.userId == user.id)
      .map((e) => e.toDisplayTransaction())
      .toList();

  return [...offlineQueue, ...remote];
});

enum TransactionSubmitOutcome {
  syncedOnline,
  savedOffline,
  failed,
}

class TransactionSubmissionController extends StateNotifier<AsyncValue<void>> {
  TransactionSubmissionController(this._ref)
      : super(const AsyncValue.data(null));

  final Ref _ref;

  Future<TransactionSubmitOutcome> submit({
    String? editingTransactionId,
    String? existingReceiptUrl,
    required AccountModel account,
    required CategoryModel category,
    CostCenterModel? costCenter,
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
    final user = _ref.read(currentUserProvider);
    if (user == null) return TransactionSubmitOutcome.failed;

    state = const AsyncValue.loading();

    final isOnline =
        await _ref.read(offlineSyncProvider.notifier).checkConnection();

    if (!isOnline) {
      await _ref.read(offlineSyncProvider.notifier).enqueueTransaction(
            actor: user,
            accountId: account.id,
            accountName: account.name,
            categoryId: category.id,
            categoryName: category.name,
            costCenterId: costCenter?.id,
            costCenterName: costCenter?.name ?? category.costCenter,
            type: type,
            amount: amount,
            baseAmount: baseAmount,
            isPpn: isPpn,
            ppnRate: ppnRate,
            ppnAmount: ppnAmount,
            isPph: isPph,
            pphRate: pphRate,
            pphAmount: pphAmount,
            fundingSource: fundingSource,
            transactionDate: transactionDate,
            description: description,
            receiptFile: receiptFile,
            existingReceiptUrl: existingReceiptUrl,
            resubmitTransactionId: editingTransactionId,
          );
      _ref.invalidate(transactionsProvider);
      state = const AsyncValue.data(null);
      return TransactionSubmitOutcome.savedOffline;
    }

    try {
      final repo = _ref.read(transactionRepositoryProvider);
      if (editingTransactionId != null && editingTransactionId.isNotEmpty) {
        await repo.resubmitOrUpdateTransaction(
          transactionId: editingTransactionId,
          actor: user,
          accountId: account.id,
          categoryId: category.id,
          costCenterId: costCenter?.id,
          type: type,
          amount: amount,
          baseAmount: baseAmount,
          isPpn: isPpn,
          ppnRate: ppnRate,
          ppnAmount: ppnAmount,
          isPph: isPph,
          pphRate: pphRate,
          pphAmount: pphAmount,
          fundingSource: fundingSource,
          transactionDate: transactionDate,
          description: description,
          newReceiptFile: receiptFile,
          existingReceiptUrl: existingReceiptUrl,
        );
      } else {
        await repo.createTransaction(
          actor: user,
          accountId: account.id,
          categoryId: category.id,
          costCenterId: costCenter?.id,
          type: type,
          amount: amount,
          baseAmount: baseAmount,
          isPpn: isPpn,
          ppnRate: ppnRate,
          ppnAmount: ppnAmount,
          isPph: isPph,
          pphRate: pphRate,
          pphAmount: pphAmount,
          fundingSource: fundingSource,
          transactionDate: transactionDate,
          description: description,
          receiptFile: receiptFile,
        );
      }
      _ref.invalidate(transactionsProvider);
      state = const AsyncValue.data(null);
      return TransactionSubmitOutcome.syncedOnline;
    } catch (e, st) {
      if (AppErrorMapper.isNetworkError(e)) {
        await _ref.read(offlineSyncProvider.notifier).enqueueTransaction(
              actor: user,
              accountId: account.id,
              accountName: account.name,
              categoryId: category.id,
              categoryName: category.name,
              costCenterId: costCenter?.id,
              costCenterName: costCenter?.name ?? category.costCenter,
              type: type,
              amount: amount,
              baseAmount: baseAmount,
              isPpn: isPpn,
              ppnRate: ppnRate,
              ppnAmount: ppnAmount,
              isPph: isPph,
              pphRate: pphRate,
              pphAmount: pphAmount,
              fundingSource: fundingSource,
              transactionDate: transactionDate,
              description: description,
              receiptFile: receiptFile,
              existingReceiptUrl: existingReceiptUrl,
              resubmitTransactionId: editingTransactionId,
            );
        _ref.invalidate(transactionsProvider);
        state = const AsyncValue.data(null);
        return TransactionSubmitOutcome.savedOffline;
      }

      state = AsyncValue.error(e, st);
      return TransactionSubmitOutcome.failed;
    }
  }

  Future<bool> deleteTransaction(String transactionId) async {
    state = const AsyncValue.loading();
    try {
      await _ref
          .read(transactionRepositoryProvider)
          .deleteTransaction(transactionId);
      _ref.invalidate(transactionsProvider);
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }
}

final transactionSubmissionProvider = StateNotifierProvider.autoDispose<
    TransactionSubmissionController, AsyncValue<void>>((ref) {
  return TransactionSubmissionController(ref);
});
