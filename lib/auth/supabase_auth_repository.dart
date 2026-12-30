import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart' as app_auth;

class SupabaseAuthRepository implements app_auth.AuthRepository {
  const SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  app_auth.AuthUser? get currentUser => _mapUser(_client.auth.currentUser);

  @override
  Stream<app_auth.AuthUser?> get authStateChanges => _client
      .auth
      .onAuthStateChange
      .map((change) => _mapUser(change.session?.user));

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    await _client.auth.signInWithPassword(email: email, password: password);
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  app_auth.AuthUser? _mapUser(User? user) {
    if (user == null) return null;
    return app_auth.AuthUser(id: user.id, email: user.email ?? '');
  }
}
