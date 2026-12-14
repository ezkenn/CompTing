import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/validators.dart';
import 'package:compting/features/reports/domain/audit_log_model.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/transactions/data/transaction_repository.dart';
import 'package:compting/features/transactions/domain/account_model.dart';
import 'package:compting/features/transactions/domain/category_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReportRepository {
  ReportRepository({required this.client});

  static const int auditPageSize = 20;
  static const int ledgerPageSize = 20;

  final SupabaseClient client;

  Future<PaginatedResult<AuditLogModel>> fetchAuditLogsPage({
    String searchQuery = '',
    String? actionFilter,
    String? tableFilter,
    DateTime? startDate,
    DateTime? endDate,
    int page = 0,
  }) async {
    final from = page * auditPageSize;
    final to = from + auditPageSize;

    var query = client.from('audit_logs').select('''
      id, actor_id, action, target_table, target_id, details, created_at,
      profiles(full_name, role)
    ''');

    if (actionFilter != null && actionFilter.isNotEmpty) {
      query = query.eq('action', actionFilter.toUpperCase());
    }
    if (tableFilter != null && tableFilter.isNotEmpty) {
      query = query.eq('target_table', tableFilter);
    }
    if (startDate != null) {
      query = query.gte('created_at', startDate.toIso8601String());
    }
    if (endDate != null) {
      final endInclusive = DateTime(
        endDate.year,
        endDate.month,
        endDate.day,
        23,
        59,
        59,
      );
      query = query.lte('created_at', endInclusive.toIso8601String());
    }

    final clean = AppValidators.sanitizePostgrestSearch(searchQuery);
    if (clean.isNotEmpty) {
      query = query.or(
        'target_table.ilike.%$clean%,action.ilike.%$clean%,details->>description.ilike.%$clean%,details->>party_name.ilike.%$clean%,details->>name.ilike.%$clean%,details->>full_name.ilike.%$clean%,details->>transaction_code.ilike.%$clean%',
      );
    }

    final rows =
        await query.order('created_at', ascending: false).range(from, to)
            as List<dynamic>;

    final hasMore = rows.length > auditPageSize;
    final items = rows
        .take(auditPageSize)
        .map((e) => AuditLogModel.fromJson(e as Map<String, dynamic>))
        .toList();
    return PaginatedResult(items: items, hasMore: hasMore, page: page);
  }

  Future<PaginatedResult<LedgerEntryModel>> fetchAccountLedgerPage({
    String? accountId,
    String? entryType,
    int page = 0,
  }) async {
    final from = page * ledgerPageSize;
    final to = from + ledgerPageSize;

    var query = client.from('ledger_entries').select('''
      id, transaction_id, account_id, entry_type, amount, balance_after, recorded_at,
      accounts(name),
      transactions(description, transaction_code)
    ''');

    if (accountId != null && accountId.isNotEmpty) {
      query = query.eq('account_id', accountId);
    }
    if (entryType != null && entryType.isNotEmpty) {
      query = query.eq('entry_type', entryType);
    }

    try {
      final rows =
          await query.order('recorded_at', ascending: false).range(from, to)
              as List<dynamic>;
      final hasMore = rows.length > ledgerPageSize;
      final items = rows
          .take(ledgerPageSize)
          .map((e) => LedgerEntryModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    } on PostgrestException {
      // Fallback jika transaction_code belum dimigrasi
      var fallbackQuery = client.from('ledger_entries').select('''
        id, transaction_id, account_id, entry_type, amount, balance_after, recorded_at,
        accounts(name),
        transactions(description)
      ''');
      if (accountId != null && accountId.isNotEmpty) {
        fallbackQuery = fallbackQuery.eq('account_id', accountId);
      }
      final rows = await fallbackQuery
          .order('recorded_at', ascending: false)
          .range(from, to) as List<dynamic>;
      final hasMore = rows.length > ledgerPageSize;
      final items = rows
          .take(ledgerPageSize)
          .map((e) => LedgerEntryModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedResult(items: items, hasMore: hasMore, page: page);
    }
  }

  Future<ProfitLossReport> fetchProfitLoss({
    required DateTime startDate,
    required DateTime endDate,
    String? costCenter,
  }) async {
    final endInclusive = DateTime(
      endDate.year,
      endDate.month,
      endDate.day,
      23,
      59,
      59,
    );

    List<dynamic> rows;
    try {
      rows = await client.rpc(
        'rpc_profit_loss_summary',
        params: {
          'p_start': startDate.toIso8601String(),
          'p_end': endInclusive.toIso8601String(),
          if (costCenter != null && costCenter.isNotEmpty)
            'p_cost_center': costCenter,
        },
      ) as List<dynamic>;
    } on PostgrestException {
      rows = await client.rpc(
        'rpc_profit_loss_summary',
        params: {
          'p_start': startDate.toIso8601String(),
          'p_end': endInclusive.toIso8601String(),
        },
      ) as List<dynamic>;
    }

    final incomeBreakdown = <CategoryBreakdown>[];
    final expenseBreakdown = <CategoryBreakdown>[];
    double totalIncome = 0;
    double totalExpense = 0;

    for (final raw in rows) {
      final row = raw as Map<String, dynamic>;
      final rowCc = (row['cost_center'] as String?) ?? 'Umum';
      if (costCenter != null &&
          costCenter.isNotEmpty &&
          rowCc.toLowerCase() != costCenter.toLowerCase()) {
        continue;
      }

      final total = (row['total_amount'] as num?)?.toDouble() ?? 0;
      final item = CategoryBreakdown(
        categoryName: (row['category_name'] as String?) ?? 'Lainnya',
        costCenter: rowCc,
        total: total,
        transactionCount: (row['transaction_count'] as num?)?.toInt() ?? 0,
      );
      if (row['type'] == TransactionType.income.dbValue) {
        totalIncome += total;
        incomeBreakdown.add(item);
      } else {
        totalExpense += total;
        expenseBreakdown.add(item);
      }
    }

    return ProfitLossReport(
      startDate: startDate,
      endDate: endDate,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      incomeBreakdown: incomeBreakdown,
      expenseBreakdown: expenseBreakdown,
      costCenterFilter: costCenter,
    );
  }

  Future<CashFlowReport> fetchCashFlow({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final accounts = await _fetchAccounts();
    final endInclusive = DateTime(
      endDate.year,
      endDate.month,
      endDate.day,
      23,
      59,
      59,
    );
    final rows = await client.rpc(
      'rpc_cash_flow_series',
      params: {
        'p_start': startDate.toIso8601String(),
        'p_end': endInclusive.toIso8601String(),
      },
    ) as List<dynamic>;

    double totalIn = 0;
    double totalOut = 0;
    final series = <CashFlowSeriesPoint>[];

    for (final raw in rows) {
      final row = raw as Map<String, dynamic>;
      final cashIn = (row['cash_in'] as num?)?.toDouble() ?? 0;
      final cashOut = (row['cash_out'] as num?)?.toDouble() ?? 0;
      final date =
          DateTime.tryParse(row['bucket_date'].toString()) ?? startDate;
      totalIn += cashIn;
      totalOut += cashOut;
      series.add(
        CashFlowSeriesPoint(
          label: DateFormatter.dayMonth(date),
          cashIn: cashIn,
          cashOut: cashOut,
        ),
      );
    }

    return CashFlowReport(
      startDate: startDate,
      endDate: endDate,
      totalCashIn: totalIn,
      totalCashOut: totalOut,
      accounts: accounts,
      series: series,
    );
  }

  Future<TaxSummaryReport> fetchTaxSummary({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final endInclusive = DateTime(
      endDate.year,
      endDate.month,
      endDate.day,
      23,
      59,
      59,
    );

    try {
      final rows = await client.rpc(
        'rpc_tax_summary',
        params: {
          'p_start': startDate.toIso8601String(),
          'p_end': endInclusive.toIso8601String(),
        },
      ) as List<dynamic>;

      if (rows.isEmpty) {
        return TaxSummaryReport(
          startDate: startDate,
          endDate: endDate,
          ppnOutput: 0,
          ppnInput: 0,
          ppnNet: 0,
          pphTotal: 0,
          taxableIncomeCount: 0,
          taxableExpenseCount: 0,
        );
      }

      final r = rows.first as Map<String, dynamic>;
      return TaxSummaryReport(
        startDate: startDate,
        endDate: endDate,
        ppnOutput: (r['ppn_output'] as num?)?.toDouble() ?? 0,
        ppnInput: (r['ppn_input'] as num?)?.toDouble() ?? 0,
        ppnNet: (r['ppn_net'] as num?)?.toDouble() ?? 0,
        pphTotal: (r['pph_total'] as num?)?.toDouble() ?? 0,
        taxableIncomeCount: (r['taxable_income_count'] as num?)?.toInt() ?? 0,
        taxableExpenseCount:
            (r['taxable_expense_count'] as num?)?.toInt() ?? 0,
      );
    } on PostgrestException {
      // Fallback jika rpc_tax_summary belum dijalankan di Supabase
      return TaxSummaryReport(
        startDate: startDate,
        endDate: endDate,
        ppnOutput: 0,
        ppnInput: 0,
        ppnNet: 0,
        pphTotal: 0,
        taxableIncomeCount: 0,
        taxableExpenseCount: 0,
      );
    }
  }

  Future<List<AccountModel>> _fetchAccounts() async {
    try {
      final rows = await client
          .from('accounts')
          .select('id, name, type, account_number, is_petty_cash, balance')
          .order('is_petty_cash', ascending: false)
          .order('name');
      return (rows as List<dynamic>)
          .map((e) => AccountModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } on PostgrestException {
      final rows = await client
          .from('accounts')
          .select('id, name, type, balance')
          .order('name');
      return (rows as List<dynamic>)
          .map((e) => AccountModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
  }
}
