import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:compting/features/reports/presentation/widgets/audit_log_viewer.dart';
import 'package:compting/features/reports/presentation/widgets/cash_flow_section.dart';
import 'package:compting/features/reports/presentation/widgets/profit_loss_section.dart';
import 'package:compting/features/reports/presentation/widgets/tax_summary_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ReportsHubPage extends ConsumerWidget {
  const ReportsHubPage({super.key});

  Future<void> _pickRange(BuildContext context, WidgetRef ref) async {
    final current = ref.read(reportDateRangeProvider);
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: current,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      ref.read(reportDateRangeProvider.notifier).state = picked;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(reportDateRangeProvider);

    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.date_range_outlined,
                      size: 17,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${DateFormatter.shortDate(range.start)} – ${DateFormatter.shortDate(range.end)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _pickRange(context, ref),
                      child: const Text('Ubah Periode'),
                    ),
                  ],
                ),
                const TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textSecondary,
                  indicatorColor: AppColors.primary,
                  tabs: [
                    Tab(text: 'Laba Rugi'),
                    Tab(text: 'Arus Kas'),
                    Tab(text: 'Pajak'),
                    Tab(text: 'Audit Log'),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          const Expanded(
            child: TabBarView(
              children: [
                ProfitLossSection(),
                CashFlowSection(),
                TaxSummarySection(),
                AuditLogViewer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
