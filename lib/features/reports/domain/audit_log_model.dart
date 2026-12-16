import 'package:compting/core/utils/currency_formatter.dart';

class AuditLogModel {
  const AuditLogModel({
    required this.id,
    required this.actorId,
    required this.action,
    required this.targetTable,
    required this.targetId,
    required this.details,
    required this.createdAt,
    this.actorName,
    this.actorRole,
  });

  final String id;
  final String actorId;
  final String action;
  final String targetTable;
  final String targetId;
  final Map<String, dynamic> details;
  final DateTime createdAt;
  final String? actorName;
  final String? actorRole;

  String get actionLabel {
    switch (action.toUpperCase()) {
      case 'INSERT':
        return 'Tambah Data';
      case 'UPDATE':
        return 'Perubahan/Approval';
      case 'DELETE':
        return 'Penghapusan Data';
      default:
        return action;
    }
  }

  String get tableLabel {
    switch (targetTable) {
      case 'transactions':
        return 'Transaksi';
      case 'debts_receivables':
        return 'Tagihan';
      case 'accounts':
        return 'Rekening & Kas';
      case 'categories':
        return 'Kategori';
      case 'cost_centers':
        return 'Cost Center';
      case 'profiles':
        return 'Pengguna';
      default:
        return targetTable;
    }
  }

  String get readableSummary {
    if (details['event'] == 'admin_password_reset') {
      return 'Admin mengganti kata sandi akun pengguna';
    }

    final parts = <String>[];

    final mainLabel = details['description'] ??
        details['party_name'] ??
        details['full_name'] ??
        details['name'];
    if (mainLabel != null && mainLabel.toString().isNotEmpty) {
      parts.add(mainLabel.toString());
    }

    if (details['code'] != null && details['code'].toString().isNotEmpty) {
      parts.add('Kode: ${details['code']}');
    }

    if (details['amount'] is num) {
      parts.add(CurrencyFormatter.format((details['amount'] as num).toDouble()));
    } else if (details['balance'] is num) {
      final bal = CurrencyFormatter.format((details['balance'] as num).toDouble());
      if (details['old_balance'] is num &&
          details['old_balance'] != details['balance']) {
        final oldBal = CurrencyFormatter.format(
          (details['old_balance'] as num).toDouble(),
        );
        parts.add('Saldo: $oldBal → $bal');
      } else {
        parts.add('Saldo: $bal');
      }
    }

    if (details['old_status'] != null &&
        details['status'] != null &&
        details['old_status'] != details['status']) {
      parts.add('Status: ${details['old_status']} → ${details['status']}');
    } else if (details['status'] != null) {
      parts.add('Status: ${details['status']}');
    }

    if (details['old_role'] != null &&
        details['role'] != null &&
        details['old_role'] != details['role']) {
      parts.add('Role: ${details['old_role']} → ${details['role']}');
    } else if (details['role'] != null && targetTable == 'profiles') {
      parts.add('Role: ${details['role']}');
    }

    if (details['is_active'] is bool && targetTable == 'profiles') {
      parts.add(
        (details['is_active'] as bool) ? 'Status: Aktif' : 'Status: Nonaktif',
      );
    }

    final note = details['rejection_note'];
    if (note != null && note.toString().isNotEmpty) {
      parts.add('Catatan: $note');
    }

    if (parts.isEmpty) {
      return details.entries.map((e) => '${e.key}: ${e.value}').join(' • ');
    }
    return parts.join(' • ');
  }

  factory AuditLogModel.fromJson(Map<String, dynamic> json) {
    final actorMap = json['profiles'] as Map<String, dynamic>?;
    final rawDetails = json['details'];
    return AuditLogModel(
      id: json['id'].toString(),
      actorId: (json['actor_id'] ?? 'system').toString(),
      action: (json['action'] as String?) ?? 'UPDATE',
      targetTable: (json['target_table'] as String?) ?? '',
      targetId: json['target_id'].toString(),
      details: rawDetails is Map<String, dynamic> ? rawDetails : const {},
      createdAt:
          DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now(),
      actorName:
          (json['actor_name'] as String?) ?? (actorMap?['full_name'] as String?),
      actorRole:
          (json['actor_role'] as String?) ?? (actorMap?['role'] as String?),
    );
  }
}
