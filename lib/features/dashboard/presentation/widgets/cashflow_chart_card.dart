import 'dart:math' as math;

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class CashFlowChartCard extends StatelessWidget {
  const CashFlowChartCard({
    super.key,
    required this.series,
    this.title = 'Grafik Arus Kas (30 Hari)',
  });

  final List<CashFlowSeriesPoint> series;
  final String title;

  /// Menghitung skala sumbu Y kelipatan bulat (per 10 jt untuk rentang puluhan juta)
  /// agar batas atas `maxY` selalu tepat di kelipatan interval dan tidak bertumpuk.
  static ({double interval, double maxY}) computeAxisScale(double maxVal) {
    final safeMax = math.max(maxVal, 1000000.0);
    double interval = 1000000.0;
    while (safeMax / interval > 8) {
      interval *= 10;
    }
    final steps = math.max(2, (safeMax / interval).ceil());
    return (interval: interval, maxY: steps * interval);
  }

  static String _formatAxisLabel(double value) {
    if (value == 0) return '0';
    if (value >= 1000000000) {
      final b = value / 1000000000;
      return '${b == b.roundToDouble() ? b.toInt() : b.toStringAsFixed(1)} M';
    }
    if (value >= 1000000) {
      final m = value / 1000000;
      return '${m == m.roundToDouble() ? m.toInt() : m.toStringAsFixed(1)} jt';
    }
    if (value >= 1000) {
      final k = value / 1000;
      return '${k == k.roundToDouble() ? k.toInt() : k.toStringAsFixed(0)} rb';
    }
    return value.toInt().toString();
  }

  @override
  Widget build(BuildContext context) {
    final maxVal = series.fold<double>(
      0,
      (prev, e) => math.max(prev, math.max(e.cashIn, e.cashOut)),
    );
    final axis = computeAxisScale(maxVal);
    final interval = axis.interval;
    final maxY = axis.maxY;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Perbandingan kas masuk vs kas keluar disetujui',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              _LegendDot(color: AppColors.accent, label: 'Masuk'),
              const SizedBox(width: 10),
              _LegendDot(color: AppColors.danger, label: 'Keluar'),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 210,
            child: BarChart(
              BarChartData(
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: interval,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.border,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: interval,
                      reservedSize: 48,
                      getTitlesWidget: (value, meta) {
                        final remainder = (value % interval).abs();
                        if (remainder > 0.01 &&
                            (interval - remainder).abs() > 0.01) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          _formatAxisLabel(value),
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.textMuted,
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= series.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            series[idx].label,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final label = rodIndex == 0 ? 'Kas Masuk' : 'Kas Keluar';
                      return BarTooltipItem(
                        '$label\n${CurrencyFormatter.format(rod.toY)}',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                ),
                barGroups: List.generate(series.length, (idx) {
                  final point = series[idx];
                  return BarChartGroupData(
                    x: idx,
                    barsSpace: 4,
                    barRods: [
                      BarChartRodData(
                        toY: point.cashIn,
                        color: AppColors.accent,
                        width: 12,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                      BarChartRodData(
                        toY: point.cashOut,
                        color: AppColors.danger,
                        width: 12,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
