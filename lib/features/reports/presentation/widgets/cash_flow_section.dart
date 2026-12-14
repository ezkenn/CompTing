import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/dashboard/presentation/widgets/cashflow_chart_card.dart';
import 'package:compting/features/reports/data/pdf_report_generator.dart';
import 'package:compting/features/reports/data/spreadsheet_export_service.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

class CashFlowSection extends ConsumerWidget {
  const CashFlowSection({super.key});

  Future<void> _exportPdf(
    BuildContext context,
    CashFlowReport report,
    String generatedBy,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Pratinjau PDF — Arus Kas')),
          body: PdfPreview(
            canChangeOrientation: false,
            canChangePageFormat: false,
            pdfFileName: 'CompTing_Arus_Kas.pdf',
            build: (_) => PdfReportGenerator.buildCashFlowPdf(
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
    CashFlowReport report, {
    required bool asExcel,
  }) async {
    try {
      final result = await SpreadsheetExportService.exportCashFlow(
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
    final cashFlowAsync = ref.watch(cashFlowReportProvider);
    final user = ref.watch(currentUserProvider);

    return cashFlowAsync.when(
      loading: () => const LoadingStateView(),
      error: (e, _) => ErrorRetryView(
        message: AppErrorMapper.toUserMessage(e),
        onRetry: () => ref.invalidate(cashFlowReportProvider),
      ),
      data: (report) {
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(cashFlowReportProvider),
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
                      'Arus Kas Bersih Periode Ini',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    CurrencyText(
                      report.netCashFlow,
                      showSign: true,
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        color: report.netCashFlow >= 0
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
                                'Kas Masuk',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 2),
                              CurrencyText(
                                report.totalCashIn,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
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
                                'Kas Keluar',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 2),
                              CurrencyText(
                                report.totalCashOut,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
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
              CashFlowChartCard(
                series: report.series,
                title:
                    'Arus Kas (${DateFormatter.shortDate(report.startDate)} – ${DateFormatter.shortDate(report.endDate)})',
              ),
              const SizedBox(height: 16),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Posisi Saldo Akhir per Akun',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () =>
                              context.push(RoutePaths.accountsLedger),
                          child: const Text('Lihat Mutasi'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ...report.accounts.map(
                      (account) => InkWell(
                        onTap: () => context.push(
                          RoutePaths.accountsLedger,
                          extra: account.id,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      account.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      account.displayType,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              CurrencyText(
                                account.balance,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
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
