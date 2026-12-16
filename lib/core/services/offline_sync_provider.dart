import 'dart:async';
import 'dart:io';

import 'package:compting/core/services/offline_sync_service.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OfflineSyncState {
  const OfflineSyncState({
    this.isOnline = true,
    this.isSyncing = false,
    this.queue = const [],
    this.lastSyncedCount = 0,
    this.lastSyncAt,
  });

  final bool isOnline;
  final bool isSyncing;
  final List<OfflineTransactionItem> queue;
  final int lastSyncedCount;
  final DateTime? lastSyncAt;

  int get pendingCount => queue.length;

  List<OfflineTransactionItem> queueForUser(String? userId) {
    if (userId == null) return const [];
    return queue.where((e) => e.userId == userId).toList();
  }

  int pendingCountForUser(String? userId) => queueForUser(userId).length;

  String? firstSyncErrorForUser(String? userId) {
    for (final item in queueForUser(userId)) {
      if (item.lastError != null && item.lastError!.trim().isNotEmpty) {
        return item.lastError;
      }
    }
    return null;
  }

  OfflineSyncState copyWith({
    bool? isOnline,
    bool? isSyncing,
    List<OfflineTransactionItem>? queue,
    int? lastSyncedCount,
    DateTime? lastSyncAt,
  }) {
    return OfflineSyncState(
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
      queue: queue ?? this.queue,
      lastSyncedCount: lastSyncedCount ?? this.lastSyncedCount,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    );
  }
}

class OfflineSyncController extends StateNotifier<OfflineSyncState> {
  OfflineSyncController(this._ref) : super(const OfflineSyncState()) {
    _ref.listen<UserProfile?>(currentUserProvider, (prev, next) {
      if (next != null &&
          prev?.id != next.id &&
          state.pendingCountForUser(next.id) > 0 &&
          !state.isSyncing) {
        unawaited(syncPending());
      }
    });
    _init();
  }

  final Ref _ref;
  final OfflineCacheStorage _storage = OfflineCacheStorage();
  Timer? _timer;

  Future<void> _init() async {
    final saved = await _storage.loadQueue();
    final online = await _storage.hasInternetConnection();
    if (!mounted) return;
    state = state.copyWith(queue: saved, isOnline: online);

    if (online && saved.isNotEmpty) {
      unawaited(syncPending());
    }

    _timer = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (!mounted) return;
      final isOnline = await _storage.hasInternetConnection();
      if (!mounted) return;
      final wasOffline = !state.isOnline;
      state = state.copyWith(isOnline: isOnline);
      if (isOnline && wasOffline) {
        _ref.invalidate(accountsProvider);
        _ref.invalidate(categoriesProvider);
        _ref.invalidate(costCentersProvider);
      }
      final actorId = _ref.read(currentUserProvider)?.id;
      if (isOnline &&
          state.pendingCountForUser(actorId) > 0 &&
          !state.isSyncing) {
        await syncPending();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<bool> checkConnection() async {
    final online = await _storage.hasInternetConnection();
    if (mounted) {
      state = state.copyWith(isOnline: online);
    }
    return online;
  }

  Future<void> enqueueTransaction({
    required UserProfile actor,
    required String accountId,
    required String accountName,
    required String categoryId,
    required String categoryName,
    String? costCenterId,
    String? costCenterName,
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
    String? existingReceiptUrl,
    String? resubmitTransactionId,
  }) async {
    final localId = 'off_${DateTime.now().millisecondsSinceEpoch}';
    final persistedReceipt = await _storage.persistReceiptLocally(
      receiptFile,
      localId,
    );

    final item = OfflineTransactionItem(
      localId: localId,
      userId: actor.id,
      userName: actor.fullName,
      accountId: accountId,
      accountName: accountName,
      categoryId: categoryId,
      categoryName: categoryName,
      costCenterId: costCenterId,
      costCenterName: costCenterName,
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
      localReceiptPath: persistedReceipt,
      existingReceiptUrl: existingReceiptUrl,
      resubmitTransactionId: resubmitTransactionId,
      createdAt: DateTime.now(),
    );

    final updated = [item, ...state.queue];
    await _storage.saveQueue(updated);
    if (mounted) {
      state = state.copyWith(queue: updated, isOnline: false);
    }
  }

  Future<void> removeQueuedItem(String id) async {
    final target = state.queue
        .where((e) => e.localId == id || e.resubmitTransactionId == id)
        .firstOrNull;
    if (target != null) {
      await _storage.deleteLocalReceipt(target.localReceiptPath);
    }
    final remaining = state.queue
        .where((e) => e.localId != id && e.resubmitTransactionId != id)
        .toList();
    await _storage.saveQueue(remaining);
    if (mounted) {
      state = state.copyWith(queue: remaining);
    }
  }

  Future<int> syncPending() async {
    if (state.isSyncing || state.queue.isEmpty) return 0;
    final actor = _ref.read(currentUserProvider);
    if (actor == null) return 0;

    final userItems = state.queueForUser(actor.id);
    if (userItems.isEmpty) return 0;

    final online = await _storage.hasInternetConnection();
    if (!online) {
      if (mounted) state = state.copyWith(isOnline: false);
      return 0;
    }

    if (mounted) state = state.copyWith(isSyncing: true, isOnline: true);

    final repo = _ref.read(transactionRepositoryProvider);
    final syncedLocalIds = <String>{};
    final errorByLocalId = <String, String?>{};
    var networkDropped = false;

    for (final item in userItems) {
      try {
        File? receiptFile;
        if (item.localReceiptPath != null &&
            item.localReceiptPath!.isNotEmpty) {
          final candidate = File(item.localReceiptPath!);
          if (await candidate.exists()) {
            receiptFile = candidate;
          }
        }

        if (item.isResubmit) {
          await repo.resubmitOrUpdateTransaction(
            transactionId: item.resubmitTransactionId!,
            actor: actor,
            accountId: item.accountId,
            categoryId: item.categoryId,
            costCenterId: item.costCenterId,
            type: item.type,
            amount: item.amount,
            baseAmount: item.baseAmount,
            isPpn: item.isPpn,
            ppnRate: item.ppnRate,
            ppnAmount: item.ppnAmount,
            isPph: item.isPph,
            pphRate: item.pphRate,
            pphAmount: item.pphAmount,
            fundingSource: item.fundingSource,
            transactionDate: item.transactionDate,
            description: item.description,
            newReceiptFile: receiptFile,
            existingReceiptUrl: item.existingReceiptUrl,
          );
        } else {
          await repo.createTransaction(
            actor: actor,
            accountId: item.accountId,
            categoryId: item.categoryId,
            costCenterId: item.costCenterId,
            type: item.type,
            amount: item.amount,
            baseAmount: item.baseAmount,
            isPpn: item.isPpn,
            ppnRate: item.ppnRate,
            ppnAmount: item.ppnAmount,
            isPph: item.isPph,
            pphRate: item.pphRate,
            pphAmount: item.pphAmount,
            fundingSource: item.fundingSource,
            transactionDate: item.transactionDate,
            description: item.description,
            receiptFile: receiptFile,
          );
        }

        await _storage.deleteLocalReceipt(item.localReceiptPath);
        syncedLocalIds.add(item.localId);
      } catch (e) {
        if (AppErrorMapper.isNetworkError(e)) {
          networkDropped = true;
          errorByLocalId[item.localId] = null;
        } else {
          errorByLocalId[item.localId] = AppErrorMapper.toUserMessage(e);
        }
      }
    }

    final remaining = <OfflineTransactionItem>[];
    for (final item in state.queue) {
      if (syncedLocalIds.contains(item.localId)) continue;
      if (errorByLocalId.containsKey(item.localId)) {
        remaining.add(item.copyWith(lastError: errorByLocalId[item.localId]));
      } else {
        remaining.add(item);
      }
    }

    final syncedCount = syncedLocalIds.length;
    await _storage.saveQueue(remaining);
    if (mounted) {
      state = state.copyWith(
        isOnline: networkDropped ? false : state.isOnline,
        isSyncing: false,
        queue: remaining,
        lastSyncedCount: syncedCount,
        lastSyncAt: syncedCount > 0 ? DateTime.now() : state.lastSyncAt,
      );
    }

    if (syncedCount > 0) {
      _ref.invalidate(transactionsProvider);
      _ref.invalidate(accountsProvider);
    }

    return syncedCount;
  }
}

final offlineSyncProvider =
    StateNotifierProvider<OfflineSyncController, OfflineSyncState>((ref) {
  return OfflineSyncController(ref);
});
