import 'package:compting/features/transactions/domain/category_model.dart';

enum TransactionStatus {
  pending('pending', 'Pending'),
  approved('approved', 'Disetujui'),
  rejected('rejected', 'Ditolak');

  const TransactionStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static TransactionStatus fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'approved':
      case 'posted':
        return TransactionStatus.approved;
      case 'rejected':
        return TransactionStatus.rejected;
      case 'pending':
      default:
        return TransactionStatus.pending;
    }
  }
}

enum FundingSource {
  companyCash('company_cash', 'Kas Perusahaan'),
  pettyCash('petty_cash', 'Kas Kecil (Petty Cash)'),
  reimbursement('reimbursement', 'Uang Pribadi (Reimburse)');

  const FundingSource(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static FundingSource fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'petty_cash':
        return FundingSource.pettyCash;
      case 'reimbursement':
        return FundingSource.reimbursement;
      case 'company_cash':
      default:
        return FundingSource.companyCash;
    }
  }
}

class TransactionModel {
  const TransactionModel({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.categoryId,
    required this.type,
    required this.amount,
    required this.description,
    required this.status,
    required this.createdAt,
    this.transactionCode,
    this.transactionDate,
    this.costCenterId,
    this.receiptUrl,
    this.rejectionNote,
    this.approvedBy,
    this.approvedAt,
    this.userName,
    this.accountName,
    this.categoryName,
    this.costCenter,
    this.approvedByName,
    this.fundingSource = FundingSource.companyCash,
    this.reimbursementStatus,
    this.baseAmount,
    this.isPpn = false,
    this.ppnRate = 11,
    this.ppnAmount = 0,
    this.isPph = false,
    this.pphRate = 2,
    this.pphAmount = 0,
    this.resubmittedCount = 0,
    this.isOfflinePending = false,
    this.localReceiptPath,
    this.syncError,
  });

  final String id;
  final String? transactionCode;
  final String userId;
  final String accountId;
  final String categoryId;
  final String? costCenterId;
  final TransactionType type;
  final double amount;
  final double? baseAmount;
  final bool isPpn;
  final double ppnRate;
  final double ppnAmount;
  final bool isPph;
  final double pphRate;
  final double pphAmount;
  final FundingSource fundingSource;
  final String? reimbursementStatus;
  final DateTime? transactionDate;
  final String description;
  final String? receiptUrl;
  final TransactionStatus status;
  final String? rejectionNote;
  final int resubmittedCount;
  final String? approvedBy;
  final DateTime? approvedAt;
  final DateTime createdAt;

  // Joined / denormalized display fields
  final String? userName;
  final String? accountName;
  final String? categoryName;
  final String? costCenter;
  final String? approvedByName;

  // Offline-first metadata (local-only)
  final bool isOfflinePending;
  final String? localReceiptPath;
  final String? syncError;

  bool get isIncome => type == TransactionType.income;
  bool get hasReceipt =>
      (receiptUrl != null && receiptUrl!.isNotEmpty) ||
      (localReceiptPath != null && localReceiptPath!.isNotEmpty);
  bool get hasTax => isPpn || isPph;
  bool get isReimbursement => fundingSource == FundingSource.reimbursement;
  double get effectiveBaseAmount => baseAmount ?? amount;

  TransactionModel copyWith({
    TransactionStatus? status,
    String? rejectionNote,
    String? approvedBy,
    String? approvedByName,
    String? receiptUrl,
    bool? isOfflinePending,
    String? syncError,
  }) {
    return TransactionModel(
      id: id,
      transactionCode: transactionCode,
      userId: userId,
      accountId: accountId,
      categoryId: categoryId,
      costCenterId: costCenterId,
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
      reimbursementStatus: reimbursementStatus,
      transactionDate: transactionDate,
      description: description,
      receiptUrl: receiptUrl ?? this.receiptUrl,
      status: status ?? this.status,
      rejectionNote: rejectionNote ?? this.rejectionNote,
      resubmittedCount: resubmittedCount,
      approvedBy: approvedBy ?? this.approvedBy,
      approvedAt: approvedAt,
      createdAt: createdAt,
      userName: userName,
      accountName: accountName,
      categoryName: categoryName,
      costCenter: costCenter,
      approvedByName: approvedByName ?? this.approvedByName,
      isOfflinePending: isOfflinePending ?? this.isOfflinePending,
      localReceiptPath: localReceiptPath,
      syncError: syncError ?? this.syncError,
    );
  }

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    final profileMap = json['profiles'] as Map<String, dynamic>?;
    final accountMap = json['accounts'] as Map<String, dynamic>?;
    final categoryMap = json['categories'] as Map<String, dynamic>?;
    final ccMap = json['cost_centers'] as Map<String, dynamic>?;

    final amount = (json['amount'] as num?)?.toDouble() ?? 0;

    return TransactionModel(
      id: json['id'].toString(),
      transactionCode: json['transaction_code'] as String?,
      userId: json['user_id'].toString(),
      accountId: json['account_id'].toString(),
      categoryId: json['category_id'].toString(),
      costCenterId: json['cost_center_id']?.toString(),
      type: TransactionType.fromString(json['type'] as String?),
      amount: amount,
      baseAmount: (json['base_amount'] as num?)?.toDouble() ?? amount,
      isPpn: (json['is_ppn'] as bool?) ?? false,
      ppnRate: (json['ppn_rate'] as num?)?.toDouble() ?? 11,
      ppnAmount: (json['ppn_amount'] as num?)?.toDouble() ?? 0,
      isPph: (json['is_pph'] as bool?) ?? false,
      pphRate: (json['pph_rate'] as num?)?.toDouble() ?? 2,
      pphAmount: (json['pph_amount'] as num?)?.toDouble() ?? 0,
      fundingSource: FundingSource.fromString(json['funding_source'] as String?),
      reimbursementStatus: json['reimbursement_status'] as String?,
      transactionDate: json['transaction_date'] != null
          ? DateTime.tryParse(json['transaction_date'].toString())
          : null,
      description: (json['description'] as String?) ?? '',
      receiptUrl: json['receipt_url'] as String?,
      status: TransactionStatus.fromString(json['status'] as String?),
      rejectionNote: json['rejection_note'] as String?,
      resubmittedCount: (json['resubmitted_count'] as num?)?.toInt() ?? 0,
      approvedBy: json['approved_by']?.toString(),
      approvedAt: json['approved_at'] != null
          ? DateTime.tryParse(json['approved_at'].toString())
          : null,
      createdAt: DateTime.tryParse(json['created_at'].toString()) ??
          DateTime.now(),
      userName:
          (json['user_name'] as String?) ?? (profileMap?['full_name'] as String?),
      accountName:
          (json['account_name'] as String?) ?? (accountMap?['name'] as String?),
      categoryName: (json['category_name'] as String?) ??
          (categoryMap?['name'] as String?),
      costCenter: (json['cost_center'] as String?) ??
          (ccMap?['name'] as String?) ??
          (categoryMap?['cost_center'] as String?),
      approvedByName: json['approved_by_name'] as String?,
      isOfflinePending: (json['is_offline_pending'] as bool?) ?? false,
      localReceiptPath: json['local_receipt_path'] as String?,
      syncError: json['sync_error'] as String?,
    );
  }

  Map<String, dynamic> toCacheJson() => {
        'id': id,
        'transaction_code': transactionCode,
        'user_id': userId,
        'account_id': accountId,
        'category_id': categoryId,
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
        'reimbursement_status': reimbursementStatus,
        'transaction_date': transactionDate?.toIso8601String(),
        'description': description,
        'receipt_url': receiptUrl,
        'status': status.dbValue,
        'rejection_note': rejectionNote,
        'resubmitted_count': resubmittedCount,
        'approved_by': approvedBy,
        'approved_at': approvedAt?.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
        'user_name': userName,
        'account_name': accountName,
        'category_name': categoryName,
        'cost_center': costCenter,
        'approved_by_name': approvedByName,
        'is_offline_pending': isOfflinePending,
        'local_receipt_path': localReceiptPath,
        'sync_error': syncError,
      };
}
