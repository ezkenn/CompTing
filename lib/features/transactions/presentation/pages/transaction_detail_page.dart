import 'dart:io';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/router/route_paths.dart';
import 'package:compting/core/services/offline_sync_provider.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/currency_text.dart';
import 'package:compting/core/widgets/receipt_viewer_page.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/approvals/data/approval_repository.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:compting/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class TransactionDetailPage extends ConsumerWidget {
  const TransactionDetailPage({
    super.key,
    required this.transaction,
  });

  final TransactionModel transaction;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi?'),
        content: const Text(
          'Transaksi yang belum disetujui ini akan dihapus permanen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              minimumSize: const Size(96, 42),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final ok = await ref
        .read(transactionSubmissionProvider.notifier)
        .deleteTransaction(transaction.id);
    if (!context.mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transaksi dihapus.'),
          backgroundColor: AppColors.success,
        ),
      );
      context.pop(true);
    } else {
      final err = ref.read(transactionSubmissionProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err != null
                ? AppErrorMapper.toUserMessage(err)
                : 'Gagal menghapus transaksi.',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final amountColor =
        transaction.isIncome ? AppColors.success : AppColors.danger;

    final isOwner = user?.id == transaction.userId;
    final isFinance = user?.role == UserRole.finance;
    final isManager = user?.role == UserRole.manager;

    final canResubmit = !transaction.isOfflinePending &&
        transaction.status == TransactionStatus.rejected &&
        (isOwner || isFinance);

    final canFinanceEdit = !transaction.isOfflinePending &&
        isFinance &&
        transaction.status == TransactionStatus.pending;

    final canReviewApproval = !transaction.isOfflinePending &&
        transaction.status == TransactionStatus.pending &&
        (isManager ||
            (isFinance &&
                !isOwner &&
                transaction.amount <=
                    ApprovalRepository.financeRoutineApprovalLimit));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Transaksi'),
        actions: [
          if (canFinanceEdit)
            IconButton(
              tooltip: 'Edit / Kategorisasi',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final updated = await context.push<bool>(
                  RoutePaths.transactionEdit,
                  extra: transaction,
                );
                if (updated == true && context.mounted) {
                  context.pop(true);
                }
              },
            ),
          if (canFinanceEdit)
            IconButton(
              tooltip: 'Hapus',
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
              onPressed: () => _confirmDelete(context, ref),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      transaction.transactionCode ??
                          transaction.type.label.toUpperCase(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: amountColor,
                        letterSpacing: 0.4,
                      ),
                    ),
                    transaction.isOfflinePending
                        ? StatusBadge.offlinePending()
                        : StatusBadge.fromTransactionStatus(transaction.status),
                  ],
                ),
                const SizedBox(height: 8),
                CurrencyText(
                  transaction.isIncome
                      ? transaction.amount
                      : -transaction.amount,
                  showSign: true,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: amountColor,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  transaction.description,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Divider(height: 26),
                _DetailRow(label: 'Tipe', value: transaction.type.label),
                _DetailRow(
                  label: 'Sumber Dana',
                  value: transaction.fundingSource.label,
                ),
                if (transaction.isReimbursement)
                  _DetailRow(
                    label: 'Status Reimburse',
                    value: transaction.reimbursementStatus == 'paid'
                        ? 'Sudah Diganti'
                        : 'Menunggu Penggantian',
                  ),
                _DetailRow(
                  label: 'Akun Kas / Bank',
                  value: transaction.accountName ?? '-',
                ),
                _DetailRow(
                  label: 'Kategori',
                  value: transaction.categoryName ?? '-',
                ),
                _DetailRow(
                  label: 'Cost Center',
                  value: transaction.costCenter ?? '-',
                ),
                if (transaction.userName != null)
                  _DetailRow(label: 'Pengaju', value: transaction.userName!),
                _DetailRow(
                  label: 'Tanggal Transaksi',
                  value: DateFormatter.shortDate(
                    transaction.transactionDate ?? transaction.createdAt,
                  ),
                ),
                _DetailRow(
                  label: 'Waktu Input',
                  value: DateFormatter.dateTime(transaction.createdAt),
                ),
                if (transaction.resubmittedCount > 0)
                  _DetailRow(
                    label: 'Pengajuan Ulang',
                    value: '${transaction.resubmittedCount} kali revisi',
                  ),
                if (transaction.approvedByName != null)
                  _DetailRow(
                    label: 'Diproses Oleh',
                    value: transaction.approvedByName!,
                  ),
              ],
            ),
          ),

          // Rincian Pajak jika ada PPN / PPh
          if (transaction.hasTax) ...[
            const SizedBox(height: 14),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Rincian Pajak (PPN & PPh)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  _DetailRow(
                    label: 'Nominal Dasar (DPP)',
                    value: CurrencyFormatter.format(
                      transaction.effectiveBaseAmount,
                    ),
                  ),
                  if (transaction.isPpn)
                    _DetailRow(
                      label: 'PPN (${transaction.ppnRate.toStringAsFixed(0)}%)',
                      value: '+ ${CurrencyFormatter.format(transaction.ppnAmount)}',
                    ),
                  if (transaction.isPph)
                    _DetailRow(
                      label: 'PPh (${transaction.pphRate}%)',
                      value: '- ${CurrencyFormatter.format(transaction.pphAmount)}',
                    ),
                  const Divider(height: 16),
                  _DetailRow(
                    label: 'Total Akhir',
                    value: CurrencyFormatter.format(transaction.amount),
                  ),
                ],
              ),
            ),
          ],

          if (transaction.status == TransactionStatus.rejected &&
              (transaction.rejectionNote ?? '').isNotEmpty) ...[
            const SizedBox(height: 14),
            AppCard(
              borderColor: AppColors.danger.withValues(alpha: 0.45),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.danger,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Alasan Penolakan',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: AppColors.danger,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          transaction.rejectionNote!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (transaction.hasReceipt) ...[
            const SizedBox(height: 16),
            const Text(
              'Bukti Nota / Struk',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (transaction.localReceiptPath != null &&
                transaction.localReceiptPath!.isNotEmpty)
              AppCard(
                padding: const EdgeInsets.all(10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    File(transaction.localReceiptPath!),
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(
                      height: 120,
                      child: Center(child: Text('Foto lokal tidak ditemukan')),
                    ),
                  ),
                ),
              )
            else if (transaction.receiptUrl != null)
              AppCard(
                padding: const EdgeInsets.all(10),
                onTap: () => ReceiptViewerPage.open(
                  context,
                  receiptUrl: transaction.receiptUrl!,
                ),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ReceiptImageWidget(
                        receiptUrl: transaction.receiptUrl!,
                        height: 200,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.zoom_in_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Ketuk foto untuk memperbesar',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
      bottomNavigationBar: _buildBottomAction(
        context,
        ref,
        canResubmit: canResubmit,
        canReviewApproval: canReviewApproval,
      ),
    );
  }

  Widget? _buildBottomAction(
    BuildContext context,
    WidgetRef ref, {
    required bool canResubmit,
    required bool canReviewApproval,
  }) {
    if (transaction.isOfflinePending) {
      return SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  onPressed: () async {
                    await ref
                        .read(offlineSyncProvider.notifier)
                        .removeQueuedItem(transaction.id);
                    if (context.mounted) context.pop(true);
                  },
                  child: const Text('Hapus Antrean'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                  ),
                  onPressed: () async {
                    final synced = await ref
                        .read(offlineSyncProvider.notifier)
                        .syncPending();
                    if (!context.mounted) return;
                    final userId = ref.read(currentUserProvider)?.id;
                    final latestErr = ref
                        .read(offlineSyncProvider)
                        .firstSyncErrorForUser(userId);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          synced > 0
                              ? 'Berhasil disinkronkan ke server!'
                              : latestErr ??
                                  'Belum dapat tersambung ke server.',
                        ),
                        backgroundColor: synced > 0
                            ? AppColors.success
                            : latestErr != null
                                ? AppColors.danger
                                : AppColors.warning,
                      ),
                    );
                    if (synced > 0) context.pop(true);
                  },
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('Sinkronkan'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (canResubmit) {
      return SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
            ),
            onPressed: () async {
              final resubmitted = await context.push<bool>(
                RoutePaths.transactionEdit,
                extra: transaction,
              );
              if (resubmitted == true && context.mounted) {
                context.pop(true);
              }
            },
            icon: const Icon(Icons.edit_note_rounded, size: 20),
            label: const Text('Edit & Ajukan Ulang (Resubmit)'),
          ),
        ),
      );
    }

    if (canReviewApproval) {
      return SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.heroDark,
            ),
            onPressed: () async {
              await context.push(RoutePaths.approvalDetail, extra: transaction);
              if (context.mounted) context.pop(true);
            },
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('Tinjau & Proses Approval'),
          ),
        ),
      );
    }

    return null;
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
