import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/features/debts/domain/debt_model.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:flutter/material.dart';

/// Badge status bergaya bersih (tanpa pill semitransparan berat),
/// mengikuti estetika halaman Manager.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.foregroundColor,
    this.backgroundColor,
    this.icon,
  });

  factory StatusBadge.fromTransactionStatus(TransactionStatus status) {
    switch (status) {
      case TransactionStatus.approved:
        return const StatusBadge(
          label: 'Disetujui',
          foregroundColor: AppColors.success,
          icon: Icons.check_circle_outline_rounded,
        );
      case TransactionStatus.rejected:
        return const StatusBadge(
          label: 'Ditolak',
          foregroundColor: AppColors.danger,
          icon: Icons.cancel_outlined,
        );
      case TransactionStatus.pending:
        return const StatusBadge(
          label: 'Pending',
          foregroundColor: AppColors.warning,
          icon: Icons.schedule_rounded,
        );
    }
  }

  factory StatusBadge.offlinePending() {
    return const StatusBadge(
      label: 'Offline Sync',
      foregroundColor: AppColors.info,
      icon: Icons.cloud_upload_outlined,
    );
  }

  factory StatusBadge.fromDebt(DebtModel debt) {
    if (debt.isPaid) {
      return const StatusBadge(
        label: 'Lunas',
        foregroundColor: AppColors.success,
        icon: Icons.verified_outlined,
      );
    }
    if (debt.isPendingApproval) {
      return const StatusBadge(
        label: 'Menunggu Approval',
        foregroundColor: AppColors.warning,
        icon: Icons.hourglass_top_rounded,
      );
    }
    if (debt.isOverdue) {
      return const StatusBadge(
        label: 'Terlambat',
        foregroundColor: AppColors.danger,
        icon: Icons.warning_amber_rounded,
      );
    }
    if (debt.isPartial) {
      return const StatusBadge(
        label: 'Sebagian',
        foregroundColor: AppColors.info,
        icon: Icons.timelapse_rounded,
      );
    }
    if (debt.isDueSoon) {
      return const StatusBadge(
        label: 'Segera Jatuh Tempo',
        foregroundColor: AppColors.warning,
        icon: Icons.notifications_active_outlined,
      );
    }
    return const StatusBadge(
      label: 'Belum Lunas',
      foregroundColor: AppColors.textSecondary,
      icon: Icons.hourglass_bottom_rounded,
    );
  }

  final String label;
  final Color foregroundColor;
  final Color? backgroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: foregroundColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
