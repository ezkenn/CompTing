import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:compting/features/transactions/domain/cost_center_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OfflineTransactionItem {
  const OfflineTransactionItem({
    required this.localId,
    required this.userId,
    required this.userName,
    required this.accountId,
    required this.accountName,
    required this.categoryId,
    required this.categoryName,
    this.costCenterId,
    this.costCenterName,
    required this.type,
    required this.amount,
    required this.baseAmount,
    required this.isPpn,
    required this.ppnRate,
    required this.ppnAmount,
    required this.isPph,
    required this.pphRate,
    required this.pphAmount,
    required this.fundingSource,
    required this.transactionDate,
    required this.description,
    this.localReceiptPath,
    this.existingReceiptUrl,
    this.resubmitTransactionId,
    required this.createdAt,
    this.lastError,
  });

  final String localId;
  final String userId;
  final String userName;
  final String accountId;
  final String accountName;
  final String categoryId;
  final String categoryName;
  final String? costCenterId;
  final String? costCenterName;
  final TransactionType type;
  final double amount;
  final double baseAmount;
  final bool isPpn;
  final double ppnRate;
  final double ppnAmount;
  final bool isPph;
  final double pphRate;
  final double pphAmount;
  final FundingSource fundingSource;
  final DateTime transactionDate;
  final String description;
  final String? localReceiptPath;
  final String? existingReceiptUrl;
  final String? resubmitTransactionId;
  final DateTime createdAt;
  final String? lastError;

  bool get isResubmit =>
      resubmitTransactionId != null && resubmitTransactionId!.isNotEmpty;

  OfflineTransactionItem copyWith({String? lastError}) {
    return OfflineTransactionItem(
      localId: localId,
      userId: userId,
      userName: userName,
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
      localReceiptPath: localReceiptPath,
      existingReceiptUrl: existingReceiptUrl,
      resubmitTransactionId: resubmitTransactionId,
      createdAt: createdAt,
      lastError: lastError,
    );
  }

  TransactionModel toDisplayTransaction() {
    return TransactionModel(
      id: resubmitTransactionId ?? localId,
      transactionCode: 'OFFLINE-${localId.substring(0, localId.length.clamp(0, 6)).toUpperCase()}',
      userId: userId,
      userName: userName,
      accountId: accountId,
      accountName: accountName,
      categoryId: categoryId,
      categoryName: categoryName,
      costCenterId: costCenterId,
      costCenter: costCenterName,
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
      receiptUrl: existingReceiptUrl,
      localReceiptPath: localReceiptPath,
      status: TransactionStatus.pending,
      createdAt: createdAt,
      isOfflinePending: true,
      syncError: lastError,
    );
  }

  Map<String, dynamic> toJson() => {
        'local_id': localId,
        'user_id': userId,
        'user_name': userName,
        'account_id': accountId,
        'account_name': accountName,
        'category_id': categoryId,
        'category_name': categoryName,
        'cost_center_id': costCenterId,
        'cost_center_name': costCenterName,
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
        'transaction_date': transactionDate.toIso8601String(),
        'description': description,
        'local_receipt_path': localReceiptPath,
        'existing_receipt_url': existingReceiptUrl,
        'resubmit_transaction_id': resubmitTransactionId,
        'created_at': createdAt.toIso8601String(),
        'last_error': lastError,
      };

  factory OfflineTransactionItem.fromJson(Map<String, dynamic> json) {
    return OfflineTransactionItem(
      localId: json['local_id'].toString(),
      userId: json['user_id'].toString(),
      userName: (json['user_name'] as String?) ?? 'Staf',
      accountId: json['account_id'].toString(),
      accountName: (json['account_name'] as String?) ?? '-',
      categoryId: json['category_id'].toString(),
      categoryName: (json['category_name'] as String?) ?? '-',
      costCenterId: json['cost_center_id']?.toString(),
      costCenterName: json['cost_center_name'] as String?,
      type: TransactionType.fromString(json['type'] as String?),
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      baseAmount: (json['base_amount'] as num?)?.toDouble() ?? 0,
      isPpn: (json['is_ppn'] as bool?) ?? false,
      ppnRate: (json['ppn_rate'] as num?)?.toDouble() ?? 11,
      ppnAmount: (json['ppn_amount'] as num?)?.toDouble() ?? 0,
      isPph: (json['is_pph'] as bool?) ?? false,
      pphRate: (json['pph_rate'] as num?)?.toDouble() ?? 2,
      pphAmount: (json['pph_amount'] as num?)?.toDouble() ?? 0,
      fundingSource: FundingSource.fromString(json['funding_source'] as String?),
      transactionDate: DateTime.tryParse(json['transaction_date'].toString()) ??
          DateTime.now(),
      description: (json['description'] as String?) ?? '',
      localReceiptPath: json['local_receipt_path'] as String?,
      existingReceiptUrl: json['existing_receipt_url'] as String?,
      resubmitTransactionId: json['resubmit_transaction_id']?.toString(),
      createdAt: DateTime.tryParse(json['created_at'].toString()) ??
          DateTime.now(),
      lastError: json['last_error'] as String?,
    );
  }
}

class OfflineCacheStorage {
  static const _queueKey = 'compting_offline_queue_v1';
  static const _accountsCacheKey = 'compting_cache_accounts_v1';
  static const _categoriesCacheKey = 'compting_cache_categories_v1';
  static const _costCentersCacheKey = 'compting_cache_cost_centers_v1';
  static const _transactionsCacheKey = 'compting_cache_transactions_v1';

  Future<bool> hasInternetConnection() async {
    if (kIsWeb) return true;
    try {
      final result = await InternetAddress.lookup('supabase.co')
          .timeout(const Duration(seconds: 4));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      try {
        final fallback = await InternetAddress.lookup('google.com')
            .timeout(const Duration(seconds: 3));
        return fallback.isNotEmpty && fallback.first.rawAddress.isNotEmpty;
      } catch (_) {
        return false;
      }
    }
  }

  Future<String?> persistReceiptLocally(File? sourceFile, String localId) async {
    if (sourceFile == null || kIsWeb) return null;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/offline_receipts');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final targetPath = '${dir.path}/$localId.jpg';
      await sourceFile.copy(targetPath);
      return targetPath;
    } catch (_) {
      return sourceFile.path;
    }
  }

  Future<void> deleteLocalReceipt(String? path) async {
    if (path == null || path.isEmpty || kIsWeb) return;
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  Future<List<OfflineTransactionItem>> loadQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_queueKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => OfflineTransactionItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveQueue(List<OfflineTransactionItem> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
      await prefs.setString(_queueKey, encoded);
    } catch (_) {}
  }

  Future<void> cacheAccounts(List<AccountModel> accounts) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _accountsCacheKey,
        jsonEncode(accounts.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<List<AccountModel>> loadCachedAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_accountsCacheKey);
      if (raw == null) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => AccountModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> cacheCategories(List<CategoryModel> categories) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _categoriesCacheKey,
        jsonEncode(categories.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<List<CategoryModel>> loadCachedCategories() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_categoriesCacheKey);
      if (raw == null) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> cacheCostCenters(List<CostCenterModel> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _costCentersCacheKey,
        jsonEncode(items.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<List<CostCenterModel>> loadCachedCostCenters() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_costCentersCacheKey);
      if (raw == null) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => CostCenterModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> cacheTransactions(
    String userId,
    List<TransactionModel> items,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '${_transactionsCacheKey}_$userId',
        jsonEncode(items.take(40).map((e) => e.toCacheJson()).toList()),
      );
    } catch (_) {}
  }

  Future<List<TransactionModel>> loadCachedTransactions(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('${_transactionsCacheKey}_$userId');
      if (raw == null) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String formatSyncError(Object error) {
    return AppErrorMapper.toUserMessage(error);
  }
}
