import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/reports/data/pdf_report_generator.dart';
import 'package:compting/features/reports/data/spreadsheet_export_service.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

class ProfitLossSection extends ConsumerWidget {
  const ProfitLossSection({super.key});

  Future<void> _exportPdf(
    BuildContext context,
    ProfitLossReport report,
    String generatedBy,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Pratinjau PDF — Laba Rugi')),
          body: PdfPreview(
            canChangeOrientation: false,
            canChangePageFormat: false,
            pdfFileName: 'CompTing_Laba_Rugi.pdf',
            build: (_) => PdfReportGenerator.buildProfitLossPdf(
              report: report,
              generatedBy: generatedBy,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _exportSheet(
    BuildContext context,
    ProfitLossReport report, {
    required bool asExcel,
  }) async {
    try {
      final result = await SpreadsheetExportService.exportProfitLoss(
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
    final reportAsync = ref.watch(profitLossReportProvider);
    final user = ref.watch(currentUserProvider);
    final costCenters = ref.watch(costCentersProvider).valueOrNull ?? const [];
    final selectedCc = ref.watch(reportCostCenterFilterProvider);

    return reportAsync.when(
      loading: () => const LoadingStateView(),
      error: (e, _) => ErrorRetryView(
        message: AppErrorMapper.toUserMessage(e),
        onRetry: () => ref.invalidate(profitLossReportProvider),
      ),
      data: (report) {
        final isProfit = report.netProfit >= 0;

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(profitLossReportProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              if (costCenters.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _CcChip(
                        label: 'Semua Cost Center',
                        selected: selectedCc == null,
                        onTap: () => ref
                            .read(reportCostCenterFilterProvider.notifier)
                            .state = null,
                      ),
                      const SizedBox(width: 8),
                      ...costCenters.map(
                        (cc) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _CcChip(
                            label: cc.name,
                            selected: selectedCc == cc.name,
                            onTap: () => ref
                                .read(reportCostCenterFilterProvider.notifier)
                                .state = cc.name,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Hero Dark Card bergaya Manager
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.heroDark,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isProfit
                          ? 'Laba Bersih Periode Ini'
                          : 'Rugi Bersih Periode Ini',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    CurrencyText(
                      report.netProfit,
                      showSign: true,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: isProfit
                            ? AppColors.accent
                            : const Color(0xFFF87171),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Total Pendapatan',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 2),
                              CurrencyText(
                                report.totalIncome,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Total Beban',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 2),
                              CurrencyText(
                                report.totalExpense,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Tombol Ekspor PDF, Excel (.xlsx), dan CSV (.csv)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () => _exportPdf(
                        context,
                        report,
                        user?.fullName ?? 'Finance',
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                      label: const Text('PDF'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () =>
                          _exportSheet(context, report, asExcel: true),
                      icon: const Icon(Icons.table_view_outlined, size: 17),
                      label: const Text('Excel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () =>
                          _exportSheet(context, report, asExcel: false),
                      icon: const Icon(Icons.description_outlined, size: 17),
                      label: const Text('CSV'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              _BreakdownCard(
                title: 'Rincian Pendapatan',
                items: report.incomeBreakdown,
                accentColor: AppColors.success,
              ),
              const SizedBox(height: 12),
              _BreakdownCard(
                title: 'Rincian Beban & Pengeluaran',
                items: report.expenseBreakdown,
                accentColor: AppColors.danger,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CcChip extends StatelessWidget {
  const _CcChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : AppColors.textSecondary,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.heroDark,
      backgroundColor: AppColors.surface,
      side: BorderSide(
        color: selected ? AppColors.heroDark : AppColors.borderStrong,
      ),
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.title,
    required this.items,
    required this.accentColor,
  });

  final String title;
  final List<CategoryBreakdown> items;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            const Text(
              'Belum ada transaksi disetujui pada kategori ini.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            )
          else
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.categoryName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '${item.costCenter} • ${item.transactionCount} transaksi',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    CurrencyText(
                      item.total,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
