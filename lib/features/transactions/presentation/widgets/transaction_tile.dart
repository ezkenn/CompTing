import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:flutter/material.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    this.onTap,
    this.showSubmitter = false,
    this.showArrow = false,
    this.dateAtBottomRight = true,
  });

  final TransactionModel transaction;
  final VoidCallback? onTap;
  final bool showSubmitter;
  final bool showArrow;
  final bool dateAtBottomRight;

  @override
  Widget build(BuildContext context) {
    final isIncome = transaction.isIncome;
    final amountColor = isIncome ? AppColors.success : AppColors.danger;

    final metaParts = <String>[
      if (transaction.categoryName != null) transaction.categoryName!,
      if (transaction.isReimbursement)
        'Reimbursement'
      else if (transaction.fundingSource == FundingSource.pettyCash)
        'Kas Kecil'
      else if (transaction.accountName != null)
        transaction.accountName!,
    ];

    final hasSubTags = transaction.hasTax ||
        transaction.resubmittedCount > 0 ||
        transaction.hasReceipt ||
        (showSubmitter && transaction.userName != null);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      borderColor: transaction.isOfflinePending
          ? AppColors.info.withValues(alpha: 0.45)
          : AppColors.border,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  metaParts.join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (hasSubTags || !dateAtBottomRight) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!dateAtBottomRight)
                        Text(
                          DateFormatter.dateTime(transaction.createdAt),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      if (showSubmitter && transaction.userName != null)
                        Text(
                          transaction.userName!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      if (transaction.hasTax)
                        Text(
                          [
                            if (transaction.isPpn) 'PPN',
                            if (transaction.isPph) 'PPh',
                          ].join('+'),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      if (transaction.resubmittedCount > 0)
                        Text(
                          'Revisi #${transaction.resubmittedCount}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.info,
                          ),
                        ),
                      if (transaction.hasReceipt)
                        const Icon(
                          Icons.attach_file_rounded,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                    ],
                  ),
                ],
                if (transaction.syncError != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Gagal sync: ${transaction.syncError}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CurrencyText(
                isIncome ? transaction.amount : -transaction.amount,
                showSign: true,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: amountColor,
                ),
              ),
              const SizedBox(height: 8),
              transaction.isOfflinePending
                  ? StatusBadge.offlinePending()
                  : StatusBadge.fromTransactionStatus(transaction.status),
              if (dateAtBottomRight) ...[
                const SizedBox(height: 8),
                Text(
                  DateFormatter.dateTime(transaction.createdAt),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
