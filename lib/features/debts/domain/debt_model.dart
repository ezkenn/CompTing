enum DebtType {
  piutang('piutang', 'Piutang (Customer)'),
  utang('utang', 'Utang (Supplier)');

  const DebtType(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static DebtType fromString(String? value) {
    if (value?.toLowerCase() == 'utang') return DebtType.utang;
    return DebtType.piutang;
  }
}

enum DebtStatus {
  unpaid('unpaid', 'Belum Lunas'),
  partial('partial', 'Dibayar Sebagian'),
  paid('paid', 'Lunas');

  const DebtStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static DebtStatus fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'paid':
        return DebtStatus.paid;
      case 'partial':
        return DebtStatus.partial;
      case 'unpaid':
      default:
        return DebtStatus.unpaid;
    }
  }
}

enum DebtApprovalStatus {
  none('none', '-'),
  pending('pending', 'Menunggu Approval'),
  approved('approved', 'Disetujui'),
  rejected('rejected', 'Ditolak');

  const DebtApprovalStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static DebtApprovalStatus fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'pending':
        return DebtApprovalStatus.pending;
      case 'approved':
        return DebtApprovalStatus.approved;
      case 'rejected':
        return DebtApprovalStatus.rejected;
      case 'none':
      default:
        return DebtApprovalStatus.none;
    }
  }
}

class DebtModel {
  const DebtModel({
    required this.id,
    required this.type,
    required this.partyName,
    required this.amount,
    required this.dueDate,
    required this.status,
    this.invoiceNumber,
    this.paidAmount = 0,
    this.isReimbursement = false,
    this.employeeId,
    this.createdBy,
    this.paymentProofUrl,
    this.approvalStatus = DebtApprovalStatus.none,
    this.requestedAccountId,
    this.requestedPaymentAmount,
    this.linkedTransactionId,
    this.notes,
    this.reminderEnabled = true,
  });

  final String id;
  final DebtType type;
  final String partyName;
  final String? invoiceNumber;
  final double amount;
  final double paidAmount;
  final DateTime dueDate;
  final DebtStatus status;
  final bool isReimbursement;
  final String? employeeId;
  final String? createdBy;
  final String? paymentProofUrl;
  final DebtApprovalStatus approvalStatus;
  final String? requestedAccountId;
  final double? requestedPaymentAmount;
  final String? linkedTransactionId;
  final String? notes;
  final bool reminderEnabled;

  bool get isPaid => status == DebtStatus.paid;
  bool get isPartial => status == DebtStatus.partial;
  bool get isPendingApproval => approvalStatus == DebtApprovalStatus.pending;
  double get remainingAmount => (amount - paidAmount).clamp(0, double.infinity);

  bool get isOverdue {
    if (isPaid) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.isBefore(today);
  }

  bool get isDueSoon {
    if (isPaid || isOverdue) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.difference(today).inDays <= 3;
  }

  int get notificationId => id.hashCode & 0x7fffffff;

  DebtModel copyWith({
    DebtStatus? status,
    double? paidAmount,
    String? linkedTransactionId,
    bool? reminderEnabled,
    DebtApprovalStatus? approvalStatus,
  }) {
    return DebtModel(
      id: id,
      type: type,
      partyName: partyName,
      invoiceNumber: invoiceNumber,
      amount: amount,
      paidAmount: paidAmount ?? this.paidAmount,
      dueDate: dueDate,
      status: status ?? this.status,
      isReimbursement: isReimbursement,
      employeeId: employeeId,
      createdBy: createdBy,
      paymentProofUrl: paymentProofUrl,
      approvalStatus: approvalStatus ?? this.approvalStatus,
      requestedAccountId: requestedAccountId,
      requestedPaymentAmount: requestedPaymentAmount,
      linkedTransactionId: linkedTransactionId ?? this.linkedTransactionId,
      notes: notes,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
    );
  }

  factory DebtModel.fromJson(Map<String, dynamic> json) {
    final amount = (json['amount'] as num?)?.toDouble() ?? 0;
    final status = DebtStatus.fromString(json['status'] as String?);
    final rawPaid = (json['paid_amount'] as num?)?.toDouble();
    final paid = rawPaid ?? (status == DebtStatus.paid ? amount : 0);

    return DebtModel(
      id: json['id'].toString(),
      type: DebtType.fromString(json['type'] as String?),
      partyName: (json['party_name'] as String?) ?? '',
      invoiceNumber: json['invoice_number'] as String?,
      amount: amount,
      paidAmount: paid,
      dueDate:
          DateTime.tryParse(json['due_date'].toString()) ?? DateTime.now(),
      status: status,
      isReimbursement: (json['is_reimbursement'] as bool?) ?? false,
      employeeId: json['employee_id']?.toString(),
      createdBy: json['created_by']?.toString(),
      paymentProofUrl: json['payment_proof_url'] as String?,
      approvalStatus:
          DebtApprovalStatus.fromString(json['approval_status'] as String?),
      requestedAccountId: json['requested_account_id']?.toString(),
      requestedPaymentAmount:
          (json['requested_payment_amount'] as num?)?.toDouble(),
      linkedTransactionId: json['linked_transaction_id']?.toString(),
      notes: json['notes'] as String?,
    );
  }
}
