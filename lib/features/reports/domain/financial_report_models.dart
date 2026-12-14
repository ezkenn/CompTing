import 'package:compting/features/transactions/domain/account_model.dart';

class CategoryBreakdown {
  const CategoryBreakdown({
    required this.categoryName,
    required this.costCenter,
    required this.total,
    required this.transactionCount,
  });

  final String categoryName;
  final String costCenter;
  final double total;
  final int transactionCount;
}

class ProfitLossReport {
  const ProfitLossReport({
    required this.startDate,
    required this.endDate,
    required this.totalIncome,
    required this.totalExpense,
    required this.incomeBreakdown,
    required this.expenseBreakdown,
    this.costCenterFilter,
  });

  final DateTime startDate;
  final DateTime endDate;
  final double totalIncome;
  final double totalExpense;
  final List<CategoryBreakdown> incomeBreakdown;
  final List<CategoryBreakdown> expenseBreakdown;
  final String? costCenterFilter;

  double get netProfit => totalIncome - totalExpense;
}

class CashFlowSeriesPoint {
  const CashFlowSeriesPoint({
    required this.label,
    required this.cashIn,
    required this.cashOut,
  });

  final String label;
  final double cashIn;
  final double cashOut;
}

class CashFlowReport {
  const CashFlowReport({
    required this.startDate,
    required this.endDate,
    required this.totalCashIn,
    required this.totalCashOut,
    required this.accounts,
    required this.series,
  });

  final DateTime startDate;
  final DateTime endDate;
  final double totalCashIn;
  final double totalCashOut;
  final List<AccountModel> accounts;
  final List<CashFlowSeriesPoint> series;

  double get netCashFlow => totalCashIn - totalCashOut;
  double get endingBalance =>
      accounts.fold(0, (sum, account) => sum + account.balance);
}

class TaxSummaryReport {
  const TaxSummaryReport({
    required this.startDate,
    required this.endDate,
    required this.ppnOutput,
    required this.ppnInput,
    required this.ppnNet,
    required this.pphTotal,
    required this.taxableIncomeCount,
    required this.taxableExpenseCount,
  });

  final DateTime startDate;
  final DateTime endDate;
  final double ppnOutput;
  final double ppnInput;
  final double ppnNet;
  final double pphTotal;
  final int taxableIncomeCount;
  final int taxableExpenseCount;

  double get totalTaxPayable => (ppnNet > 0 ? ppnNet : 0) + pphTotal;
}

class LedgerEntryModel {
  const LedgerEntryModel({
    required this.id,
    required this.transactionId,
    required this.accountId,
    required this.entryType,
    required this.amount,
    required this.balanceAfter,
    required this.recordedAt,
    this.accountName,
    this.transactionDescription,
    this.transactionCode,
  });

  final String id;
  final String transactionId;
  final String accountId;
  final String entryType; // credit (in) or debit (out)
  final double amount;
  final double balanceAfter;
  final DateTime recordedAt;
  final String? accountName;
  final String? transactionDescription;
  final String? transactionCode;

  bool get isCredit => entryType.toLowerCase() == 'credit';

  factory LedgerEntryModel.fromJson(Map<String, dynamic> json) {
    final accMap = json['accounts'] as Map<String, dynamic>?;
    final trxMap = json['transactions'] as Map<String, dynamic>?;
    return LedgerEntryModel(
      id: json['id'].toString(),
      transactionId: json['transaction_id'].toString(),
      accountId: json['account_id'].toString(),
      entryType: (json['entry_type'] as String?) ?? 'debit',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      balanceAfter: (json['balance_after'] as num?)?.toDouble() ?? 0,
      recordedAt: DateTime.tryParse(json['recorded_at'].toString()) ??
          DateTime.now(),
      accountName: accMap?['name'] as String?,
      transactionDescription: trxMap?['description'] as String?,
      transactionCode: trxMap?['transaction_code'] as String?,
    );
  }
}
