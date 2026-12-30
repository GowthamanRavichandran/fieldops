import 'package:fieldops_flutter/auth/auth_bloc.dart';
import 'package:fieldops_flutter/auth/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('starts unauthenticated when there is no Supabase session', () async {
    final repository = _FakeAuthRepository();
    final bloc = AuthBloc(repository);
    addTearDown(bloc.close);

    bloc.add(const AuthStarted());
    final state = await bloc.stream.firstWhere(
      (state) => state.status == AuthStatus.unauthenticated,
    );

    expect(state.user, isNull);
  });

  test(
    'signs in with credentials and exposes only the authenticated user',
    () async {
      final repository = _FakeAuthRepository();
      final bloc = AuthBloc(repository);
      addTearDown(bloc.close);
      bloc.add(const AuthStarted());
      await bloc.stream.firstWhere(
        (state) => state.status == AuthStatus.unauthenticated,
      );

      bloc.add(const SignInSubmitted('tech@example.com', 'correct-password'));
      final state = await bloc.stream.firstWhere(
        (state) => state.status == AuthStatus.authenticated,
      );

      expect(repository.lastEmail, 'tech@example.com');
      expect(state.user?.email, 'tech@example.com');
    },
  );

  test('does not expose provider details when authentication fails', () async {
    final repository = _FakeAuthRepository()
      ..signInError = Exception('internal provider response');
    final bloc = AuthBloc(repository);
    addTearDown(bloc.close);
    bloc.add(const AuthStarted());
    await bloc.stream.firstWhere(
      (state) => state.status == AuthStatus.unauthenticated,
    );

    bloc.add(const SignInSubmitted('tech@example.com', 'wrong-password'));
    final state = await bloc.stream.firstWhere(
      (state) => state.status == AuthStatus.failure,
    );

    expect(state.errorMessage, isNot(contains('internal provider response')));
    expect(state.errorMessage, isNotEmpty);
  });

  test('demo mode can be entered without an authenticated session', () async {
    final bloc = AuthBloc(_FakeAuthRepository());
    addTearDown(bloc.close);
    bloc.add(const AuthStarted());
    await bloc.stream.firstWhere(
      (state) => state.status == AuthStatus.unauthenticated,
    );

    bloc.add(const DemoModeRequested());
    final state = await bloc.stream.firstWhere(
      (state) => state.status == AuthStatus.demo,
    );

    expect(state.user, isNull);
  });
}

class _FakeAuthRepository implements AuthRepository {
  AuthUser? user;
  Object? signInError;
  String? lastEmail;

  @override
  AuthUser? get currentUser => user;

  @override
  Stream<AuthUser?> get authStateChanges => const Stream.empty();

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    if (signInError case final error?) throw error;
    lastEmail = email;
    user = AuthUser(id: 'user-1', email: email);
  }

  @override
  Future<void> signOut() async {
    user = null;
  }
}
