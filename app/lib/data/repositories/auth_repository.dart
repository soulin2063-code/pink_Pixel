import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/role_assignment.dart';

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Session? get currentSession => _client.auth.currentSession;

  Stream<AuthState> get onAuthStateChange => _client.auth.onAuthStateChange;

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  Future<void> resetPasswordForEmail(String email) async {
    await _client.auth.resetPasswordForEmail(email.trim());
  }

  Future<List<RoleAssignment>> fetchMyRoles() async {
    final data = await _client.rpc('rpc_my_roles');
    final list = (data as List<dynamic>? ?? const <dynamic>[]);
    return list
        .map((item) => RoleAssignment.fromMap(Map<String, dynamic>.from(item as Map)))
        .toList(growable: false);
  }
}
