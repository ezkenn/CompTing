import 'dart:async';
import 'dart:io';

import 'package:compting/features/auth/data/auth_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Memetakan exception teknis/backend ke pesan aman yang ramah pengguna.
abstract final class AppErrorMapper {
  static bool isNetworkError(Object error) {
    if (error is SocketException || error is TimeoutException) return true;
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('handshakeexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('connection closed') ||
        text.contains('software caused connection abort') ||
        text.contains('clientexception') ||
        text.contains('timed out');
  }

  static String toUserMessage(
    Object error, {
    String fallback = 'Terjadi kesalahan. Silakan coba lagi beberapa saat.',
  }) {
    if (kDebugMode) {
      debugPrint('[AppErrorMapper] $error');
    }

    if (error is AuthExceptionMessage) {
      return error.message;
    }

    if (error is ArgumentError) {
      return error.message?.toString() ?? 'Data yang dimasukkan tidak valid.';
    }

    if (error is TimeoutException) {
      return 'Koneksi ke server melebihi batas waktu. Periksa jaringan Anda.';
    }

    if (error is SocketException || isNetworkError(error)) {
      return 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.';
    }

    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return 'Email atau kata sandi salah.';
      }
      if (msg.contains('email not confirmed')) {
        return 'Email akun belum terverifikasi. Hubungi admin.';
      }
      if (msg.contains('too many requests') || msg.contains('rate limit')) {
        return 'Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.';
      }
      return 'Autentikasi gagal. Periksa kembali kredensial Anda.';
    }

    if (error is PostgrestException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('saldo akun tidak mencukupi')) {
        return 'Saldo akun tidak mencukupi untuk menyetujui pengeluaran ini.';
      }
      if (msg.contains('pembayaran utang di atas rp 5.000.000')) {
        return 'Pembayaran utang di atas Rp 5.000.000 memerlukan persetujuan Manager.';
      }
      if (msg.contains('di atas rp 5.000.000')) {
        return 'Transaksi di atas Rp 5.000.000 memerlukan persetujuan Manager.';
      }
      if (msg.contains('transaksi milik sendiri')) {
        return 'Anda tidak dapat menyetujui atau menolak transaksi milik sendiri.';
      }
      if (msg.contains('sudah berstatus')) {
        return 'Transaksi ini sudah diproses sebelumnya.';
      }
      if (msg.contains('sudah berstatus lunas') ||
          msg.contains('sudah lunas')) {
        return 'Tagihan ini sudah berstatus lunas.';
      }
      if (msg.contains('nominal pembayaran tidak valid')) {
        return 'Nominal pembayaran melebihi sisa tagihan.';
      }
      if (error.code == 'PGRST202') {
        return 'Fungsi server belum diperbarui. Jalankan ulang supabase_migration.sql di Supabase SQL Editor.';
      }
      if (msg.contains('kata sandi baru wajib')) {
        return 'Kata sandi baru wajib 8 hingga 128 karakter.';
      }
      if (msg.contains('akun pengguna tidak ditemukan')) {
        return 'Akun pengguna tidak ditemukan di sistem autentikasi.';
      }
      if (msg.contains('permission denied for table users')) {
        return 'Izin ubah auth.users dibatasi oleh proyek Supabase ini. Gunakan Supabase Edge Function atau Dashboard Auth.';
      }
      if (msg.contains('akses ditolak') || error.code == '42501') {
        return 'Anda tidak memiliki izin untuk melakukan tindakan ini.';
      }
      if (error.code == '23505') {
        return 'Data dengan nama atau kode yang sama sudah terdaftar.';
      }
      if (error.code == '23503') {
        return 'Data ini masih digunakan oleh transaksi lain dan tidak dapat dihapus.';
      }
      return 'Gagal memproses data di server. Silakan coba lagi.';
    }

    if (error is StorageException) {
      return 'Gagal memproses berkas bukti transaksi. Pastikan ukuran dan format gambar valid.';
    }

    return fallback;
  }
}
