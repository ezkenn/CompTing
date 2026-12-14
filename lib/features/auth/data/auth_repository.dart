import 'dart:async';

import 'package:compting/core/utils/error_mapper.dart';
import 'package:compting/features/auth/domain/user_profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthExceptionMessage implements Exception {
  const AuthExceptionMessage(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthRepository {
  AuthRepository({required this.client});

  final SupabaseClient client;

  Future<UserProfile?> getCurrentProfile() async {
    final user = client.auth.currentUser;
    if (user == null) return null;

    Map<String, dynamic>? row;
    try {
      row = await client
          .from('profiles')
          .select('id, full_name, email, role, is_active')
          .eq('id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 15));
    } on PostgrestException {
      // Fallback jika kolom email/is_active belum dimigrasi
      row = await client
          .from('profiles')
          .select('id, full_name, role')
          .eq('id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 15));
    }

    if (row == null) {
      await client.auth.signOut();
      return null;
    }

    final profile = UserProfile.fromJson(row, emailFallback: user.email ?? '');
    if (!profile.isActive) {
      await client.auth.signOut();
      return null;
    }
    return profile;
  }

  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();

    try {
      final response = await client.auth
          .signInWithPassword(
            email: cleanEmail,
            password: password,
          )
          .timeout(const Duration(seconds: 15));
      final user = response.user;
      if (user == null) {
        throw const AuthExceptionMessage('Autentikasi gagal. Coba lagi.');
      }

      Map<String, dynamic>? row;
      try {
        row = await client
            .from('profiles')
            .select('id, full_name, email, role, is_active')
            .eq('id', user.id)
            .maybeSingle()
            .timeout(const Duration(seconds: 15));
      } on PostgrestException {
        row = await client
            .from('profiles')
            .select('id, full_name, role')
            .eq('id', user.id)
            .maybeSingle()
            .timeout(const Duration(seconds: 15));
      }

      if (row == null) {
        await client.auth.signOut();
        throw const AuthExceptionMessage(
          'Profil akun belum terdaftar di sistem. Hubungi Admin.',
        );
      }

      final profile =
          UserProfile.fromJson(row, emailFallback: user.email ?? cleanEmail);
      if (!profile.isActive) {
        await client.auth.signOut();
        throw const AuthExceptionMessage(
          'Akun Anda sedang dinonaktifkan oleh Admin.',
        );
      }

      return profile;
    } on TimeoutException {
      throw const AuthExceptionMessage(
        'Koneksi ke server melebihi batas waktu. Periksa jaringan Anda dan coba lagi.',
      );
    } on AuthException catch (e) {
      throw AuthExceptionMessage(AppErrorMapper.toUserMessage(e));
    } on PostgrestException catch (_) {
      throw const AuthExceptionMessage(
        'Gagal memuat profil pengguna. Coba lagi beberapa saat.',
      );
    }
  }

  Future<void> signOut() async {
    await client.auth.signOut();
  }
}
