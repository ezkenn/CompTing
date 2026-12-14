import 'dart:async';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/core/utils/validators.dart';
import 'package:compting/core/widgets/app_card.dart';
import 'package:compting/core/widgets/app_text_field.dart';
import 'package:compting/core/widgets/state_views.dart';
import 'package:compting/core/widgets/status_badge.dart';
import 'package:compting/features/admin/presentation/providers/admin_provider.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:compting/features/auth/presentation/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AdminUsersPage extends ConsumerStatefulWidget {
  const AdminUsersPage({super.key});

  @override
  ConsumerState<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends ConsumerState<AdminUsersPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _debounce;

  String _searchQuery = '';
  UserRole? _roleFilter;
  final List<UserProfile> _users = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  String? _error;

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
      final res = await ref.read(adminRepositoryProvider).fetchUsersPage(
            searchQuery: _searchQuery,
            roleFilter: _roleFilter,
            page: reset ? 0 : _page,
          );
      if (!mounted) return;
      setState(() {
        if (reset) _users.clear();
        _users.addAll(res.items);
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

  Future<void> _openResetPasswordDialog(UserProfile target) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _ResetPasswordDialog(target: target),
    );

    if (!mounted || result == null) return;
    if (result == 'ok') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Kata sandi ${target.fullName} berhasil diperbarui!',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _openEditUserSheet(UserProfile target) async {
    final currentUser = ref.read(currentUserProvider);
    final isSelf = target.id == currentUser?.id;
    var selectedRole = target.role;
    var isActive = target.isActive;
    var saving = false;

    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderStrong,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Atur Akses — ${target.fullName}',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (target.email.isNotEmpty)
                  Text(
                    target.email,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(height: 16),
                DropdownButtonFormField<UserRole>(
                  key: ValueKey('role-${target.id}-$selectedRole'),
                  initialValue: selectedRole,
                  decoration: InputDecoration(
                    labelText: 'Peran (Role)',
                    helperText: isSelf
                        ? 'Tidak dapat menurunkan peran akun Admin sendiri.'
                        : null,
                  ),
                  items: UserRole.values
                      .map(
                        (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                      )
                      .toList(),
                  onChanged: (isSelf || saving)
                      ? null
                      : (v) {
                          if (v != null) setModalState(() => selectedRole = v);
                        },
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.accent,
                  title: const Text(
                    'Status Akun Aktif',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    isSelf
                        ? 'Tidak dapat menonaktifkan akun sendiri.'
                        : 'Nonaktifkan jika karyawan sudah tidak bertugas.',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: isActive,
                  onChanged: (isSelf || saving)
                      ? null
                      : (v) => setModalState(() => isActive = v),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () => Navigator.of(ctx).pop('reset_password'),
                    icon: const Icon(Icons.lock_reset_rounded, size: 18),
                    label: const Text('Ganti Kata Sandi Pengguna'),
                  ),
                ),
                if (!isSelf) ...[
                  const SizedBox(height: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.heroDark,
                    ),
                    onPressed: saving
                        ? null
                        : () async {
                            setModalState(() => saving = true);
                            final ok = await ref
                                .read(adminActionProvider.notifier)
                                .updateUser(
                                  userId: target.id,
                                  role: selectedRole,
                                  isActive: isActive,
                                );
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop(ok ? 'saved' : 'save_error');
                            }
                          },
                    child: Text(saving ? 'Menyimpan...' : 'Simpan Perubahan'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (!mounted || action == null) return;

    if (action == 'saved') {
      // Langsung perbarui tampilan list secara instan lalu sinkron ulang dari server
      setState(() {
        final idx = _users.indexWhere((u) => u.id == target.id);
        if (idx != -1) {
          _users[idx] = _users[idx].copyWith(
            role: selectedRole,
            isActive: isActive,
          );
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hak akses pengguna diperbarui.'),
          backgroundColor: AppColors.success,
        ),
      );
      await _load(reset: true);
    } else if (action == 'save_error') {
      final err = ref.read(adminActionProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err != null
                ? AppErrorMapper.toUserMessage(err)
                : 'Gagal menyimpan perubahan hak akses.',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
    } else if (action == 'reset_password') {
      await _openResetPasswordDialog(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Cari nama atau email pengguna...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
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
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _RoleChip(
                      label: 'Semua Role',
                      selected: _roleFilter == null,
                      onTap: () {
                        setState(() => _roleFilter = null);
                        _load(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    ...UserRole.values.map(
                      (r) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _RoleChip(
                          label: r.label,
                          selected: _roleFilter == r,
                          onTap: () {
                            setState(() => _roleFilter = r);
                            _load(reset: true);
                          },
                        ),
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
              : _error != null && _users.isEmpty
                  ? ErrorRetryView(
                      message: _error!,
                      onRetry: () => _load(reset: true),
                    )
                  : _users.isEmpty
                      ? const EmptyStateView(
                          icon: Icons.group_outlined,
                          title: 'Tidak Ada Pengguna',
                          subtitle:
                              'Tambah akun baru melalui Supabase Auth lalu atur role-nya di sini.',
                        )
                      : RefreshIndicator(
                          onRefresh: () => _load(reset: true),
                          child: ListView.separated(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                            itemCount: _users.length + 1,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              if (index == _users.length) {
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
                                return const SizedBox.shrink();
                              }

                              final u = _users[index];
                              return AppCard(
                                onTap: () => _openEditUserSheet(u),
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            u.fullName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                            ),
                                          ),
                                          if (u.email.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              u.email,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 8,
                                            children: [
                                              StatusBadge(
                                                label: u.role.label,
                                                foregroundColor:
                                                    AppColors.primary,
                                              ),
                                              StatusBadge(
                                                label: u.isActive
                                                    ? 'Aktif'
                                                    : 'Nonaktif',
                                                foregroundColor: u.isActive
                                                    ? AppColors.success
                                                    : AppColors.danger,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: AppColors.textMuted,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

class _ResetPasswordDialog extends ConsumerStatefulWidget {
  const _ResetPasswordDialog({required this.target});

  final UserProfile target;

  @override
  ConsumerState<_ResetPasswordDialog> createState() =>
      _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends ConsumerState<_ResetPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);

    final ok = await ref.read(adminActionProvider.notifier).resetUserPassword(
          userId: widget.target.id,
          newPassword: _passCtrl.text,
        );

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop('ok');
    } else {
      final err = ref.read(adminActionProvider).error;
      Navigator.of(context).pop(
        err != null
            ? AppErrorMapper.toUserMessage(err)
            : 'Gagal mengganti kata sandi pengguna.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Ganti Kata Sandi — ${widget.target.fullName}'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Masukkan kata sandi baru minimal 8 karakter untuk akun pengguna ini.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Kata Sandi Baru',
                controller: _passCtrl,
                hintText: 'Minimal 8 karakter',
                obscureText: _obscure,
                validator: AppValidators.password,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Konfirmasi Kata Sandi Baru',
                controller: _confirmCtrl,
                hintText: 'Ulangi kata sandi baru',
                obscureText: _obscure,
                validator: (v) {
                  if (v == null || v.isEmpty) {
                    return 'Konfirmasi kata sandi wajib diisi';
                  }
                  if (v != _passCtrl.text) {
                    return 'Kata sandi tidak cocok';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.heroDark,
            minimumSize: const Size(120, 42),
          ),
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Menyimpan...' : 'Simpan Sandi'),
        ),
      ],
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({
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
