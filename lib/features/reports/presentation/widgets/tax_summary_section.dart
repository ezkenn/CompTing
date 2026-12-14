import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/features/dashboard/presentation/widgets/summary_metric_card.dart';
import 'package:compting/features/reports/data/spreadsheet_export_service.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TaxSummarySection extends ConsumerWidget {
  const TaxSummarySection({super.key});

  Future<void> _exportSheet(
    BuildContext context,
    TaxSummaryReport report, {
    required bool asExcel,
  }) async {
    try {
      final result = await SpreadsheetExportService.exportTaxSummary(
        report: report,
        asExcel: asExcel,
      );
      if (!context.mounted) return;
      await SpreadsheetExportService.showExportSuccessDialog(context, result);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppErrorMapper.toUserMessage(e)),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final taxAsync = ref.watch(taxSummaryReportProvider);

    return taxAsync.when(
      loading: () => const LoadingStateView(),
      error: (e, _) => ErrorRetryView(
        message: AppErrorMapper.toUserMessage(e),
        onRetry: () => ref.invalidate(taxSummaryReportProvider),
      ),
      data: (report) {
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(taxSummaryReportProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.heroDark,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Estimasi Utang Pajak Periode Ini (PPN + PPh)',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 6),
                    CurrencyText(
                      report.totalTaxPayable,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Dihitung otomatis dari transaksi disetujui yang dicentang PPN / PPh.',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () =>
                          _exportSheet(context, report, asExcel: true),
                      icon: const Icon(Icons.table_view_outlined, size: 17),
                      label: const Text('Ekspor Excel (.xlsx)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () =>
                          _exportSheet(context, report, asExcel: false),
                      icon: const Icon(Icons.description_outlined, size: 17),
                      label: const Text('Ekspor CSV'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: SummaryMetricCard(
                      label: 'Trx Pemasukan Pajak',
                      value: '${report.taxableIncomeCount}',
                      icon: Icons.receipt_outlined,
                      accentColor: AppColors.success,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SummaryMetricCard(
                      label: 'Trx Pengeluaran Pajak',
                      value: '${report.taxableExpenseCount}',
                      icon: Icons.receipt_long_outlined,
                      accentColor: AppColors.info,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Rekapitulasi PPN (Pajak Pertambahan Nilai)',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _TaxLine(
                      'PPN Keluaran (Pemasukan)',
                      report.ppnOutput,
                      color: AppColors.textPrimary,
                    ),
                    _TaxLine(
                      'PPN Masukan (Pengeluaran)',
                      report.ppnInput,
                      color: AppColors.textSecondary,
                    ),
                    const Divider(height: 20),
                    _TaxLine(
                      report.ppnNet >= 0
                          ? 'PPN Kurang Bayar (Terutang)'
                          : 'PPN Lebih Bayar',
                      report.ppnNet,
                      color: report.ppnNet >= 0
                          ? AppColors.danger
                          : AppColors.success,
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Rekapitulasi PPh (Pajak Penghasilan)',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _TaxLine(
                      'Total PPh Terpotong (Kewajiban Setor)',
                      report.pphTotal,
                      color: AppColors.warning,
                      bold: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TaxLine extends StatelessWidget {
  const _TaxLine(
    this.label,
    this.amount, {
    required this.color,
    this.bold = false,
  });

  final String label;
  final double amount;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          CurrencyText(
            amount,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
