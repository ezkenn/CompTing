import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/services/offline_sync_provider.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Banner status koneksi & sinkronisasi offline bergaya bersih (Manager style).
class OfflineSyncBanner extends ConsumerWidget {
  const OfflineSyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserProvider)?.id;
    final syncState = ref.watch(offlineSyncProvider);
    final pendingCount = syncState.pendingCountForUser(userId);
    final firstError = syncState.firstSyncErrorForUser(userId);

    if (syncState.isOnline && pendingCount == 0) {
      return const SizedBox.shrink();
    }

    final isOffline = !syncState.isOnline;
    final hasError = !isOffline && firstError != null;
    final accentColor = isOffline
        ? AppColors.warning
        : hasError
            ? AppColors.danger
            : AppColors.info;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            isOffline
                ? Icons.cloud_off_rounded
                : hasError
                    ? Icons.sync_problem_rounded
                    : Icons.cloud_upload_outlined,
            size: 19,
            color: accentColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOffline
                      ? 'Mode Offline Aktif'
                      : '$pendingCount Transaksi Menunggu Sinkronisasi',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  isOffline
                      ? pendingCount > 0
                          ? '$pendingCount transaksi tersimpan lokal & akan otomatis dikirim saat online.'
                          : 'Input transaksi tetap berjalan dan akan tersimpan lokal di perangkat.'
                      : firstError ??
                          'Koneksi stabil. Ketuk sinkronkan untuk mengirim ke server.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (pendingCount > 0) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: syncState.isSyncing
                  ? null
                  : () async {
                      final synced = await ref
                          .read(offlineSyncProvider.notifier)
                          .syncPending();
                      if (!context.mounted) return;
                      final latestState = ref.read(offlineSyncProvider);
                      final latestError =
                          latestState.firstSyncErrorForUser(userId);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            synced > 0
                                ? '$synced transaksi offline berhasil disinkronkan!'
                                : latestError ??
                                    'Belum dapat menyinkronkan. Periksa koneksi internet.',
                          ),
                          backgroundColor: synced > 0
                              ? AppColors.success
                              : latestError != null
                                  ? AppColors.danger
                                  : AppColors.warning,
                        ),
                      );
                    },
              child: syncState.isSyncing
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Sync'),
            ),
          ],
        ],
      ),
    );
  }
}
