import 'dart:async';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/features/reports/domain/audit_log_model.dart';
import 'package:compting/features/reports/presentation/providers/report_provider.dart';
import 'package:compting/features/reports/presentation/widgets/audit_log_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tampilan Log Aktivitas lengkap dengan Search, Filter (Modul, Aksi, Tanggal),
/// dan Server-Side Pagination. Digunakan di Admin dan Laporan.
class AuditLogViewer extends ConsumerStatefulWidget {
  const AuditLogViewer({super.key});

  @override
  ConsumerState<AuditLogViewer> createState() => _AuditLogViewerState();
}

class _AuditLogViewerState extends ConsumerState<AuditLogViewer> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _debounce;

  String _searchQuery = '';
  String? _actionFilter;
  String? _tableFilter;
  DateTimeRange? _dateRange;

  final List<AuditLogModel> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  String? _error;

  static const _modules = <(String?, String)>[
    (null, 'Semua Modul'),
    ('transactions', 'Transaksi'),
    ('debts_receivables', 'Tagihan'),
    ('accounts', 'Rekening & Kas'),
    ('profiles', 'Pengguna'),
    ('categories', 'Kategori'),
    ('cost_centers', 'Cost Center'),
  ];

  static const _actions = <(String?, String)>[
    (null, 'Semua'),
    ('INSERT', 'Tambah Data'),
    ('UPDATE', 'Perubahan/Approval'),
    ('DELETE', 'Penghapusan Data'),
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore || _loading) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _load(reset: false);
    }
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      setState(() => _searchQuery = val.trim());
      _load(reset: true);
    });
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _dateRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 30)),
            end: now,
          ),
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() => _dateRange = picked);
      await _load(reset: true);
    }
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 0;
        _hasMore = true;
      });
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final res = await ref.read(reportRepositoryProvider).fetchAuditLogsPage(
            searchQuery: _searchQuery,
            actionFilter: _actionFilter,
            tableFilter: _tableFilter,
            startDate: _dateRange?.start,
            endDate: _dateRange?.end,
            page: reset ? 0 : _page,
          );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(res.items);
        _hasMore = res.hasMore;
        _page = res.page + 1;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrorMapper.toUserMessage(e);
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        hintText: 'Cari deskripsi, nama, kode transaksi...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: _dateRange != null
                        ? 'Hapus Filter Tanggal'
                        : 'Filter Tanggal',
                    style: IconButton.styleFrom(
                      side: BorderSide(
                        color: _dateRange != null
                            ? AppColors.heroDark
                            : AppColors.borderStrong,
                      ),
                      backgroundColor: _dateRange != null
                          ? AppColors.heroDark
                          : AppColors.surface,
                      foregroundColor: _dateRange != null
                          ? Colors.white
                          : AppColors.textSecondary,
                    ),
                    onPressed: _dateRange != null
                        ? () {
                            setState(() => _dateRange = null);
                            _load(reset: true);
                          }
                        : _pickDateRange,
                    icon: Icon(
                      _dateRange != null
                          ? Icons.event_busy_outlined
                          : Icons.date_range_outlined,
                      size: 20,
                    ),
                  ),
                ],
              ),
              if (_dateRange != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Periode: ${DateFormatter.shortDate(_dateRange!.start)} – ${DateFormatter.shortDate(_dateRange!.end)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (tableKey, label) in _modules)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _LogChip(
                          label: label,
                          selected: _tableFilter == tableKey,
                          onTap: () {
                            setState(() => _tableFilter = tableKey);
                            _load(reset: true);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (actionKey, label) in _actions)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _LogChip(
                          label: label,
                          selected: _actionFilter == actionKey,
                          onTap: () {
                            setState(() => _actionFilter = actionKey);
                            _load(reset: true);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const LoadingStateView()
              : _error != null && _items.isEmpty
                  ? ErrorRetryView(
                      message: _error!,
                      onRetry: () => _load(reset: true),
                    )
                  : _items.isEmpty
                      ? const EmptyStateView(
                          icon: Icons.history_rounded,
                          title: 'Belum Ada Log Aktivitas',
                          subtitle:
                              'Semua aktivitas transaksi, persetujuan, tagihan, pengguna, dan master data akan tercatat otomatis di sini.',
                        )
                      : RefreshIndicator(
                          onRefresh: () => _load(reset: true),
                          child: ListView.separated(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                            itemCount: _items.length + 1,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              if (index == _items.length) {
                                if (_loadingMore) {
                                  return const Padding(
                                    padding: EdgeInsets.all(14),
                                    child: Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  );
                                }
                                if (_hasMore) {
                                  return Center(
                                    child: TextButton(
                                      onPressed: () => _load(reset: false),
                                      child: const Text('Muat Lebih Banyak'),
                                    ),
                                  );
                                }
                                return const Padding(
                                  padding: EdgeInsets.only(top: 6),
                                  child: Center(
                                    child: Text(
                                      'Semua log sudah ditampilkan',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                                );
                              }
                              return AuditLogTile(log: _items[index]);
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

class _LogChip extends StatelessWidget {
  const _LogChip({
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
