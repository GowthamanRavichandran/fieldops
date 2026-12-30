import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'auth_repository.dart';

sealed class AuthEvent {
  const AuthEvent();
}

final class AuthStarted extends AuthEvent {
  const AuthStarted();
}

final class SignInSubmitted extends AuthEvent {
  const SignInSubmitted(this.email, this.password);

  final String email;
  final String password;
}

final class DemoModeRequested extends AuthEvent {
  const DemoModeRequested();
}

final class DemoModeExited extends AuthEvent {
  const DemoModeExited();
}

final class SignOutRequested extends AuthEvent {
  const SignOutRequested();
}

final class _AuthSessionChanged extends AuthEvent {
  const _AuthSessionChanged(this.user);

  final AuthUser? user;
}

enum AuthStatus {
  initial,
  checking,
  unauthenticated,
  signingIn,
  authenticated,
  demo,
  failure,
}

class AuthState {
  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.errorMessage,
  });

  final AuthStatus status;
  final AuthUser? user;
  final String? errorMessage;
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc(this._repository) : super(const AuthState()) {
    on<AuthEvent>(_onEvent, transformer: sequential());
    _sessionSubscription = _repository.authStateChanges.listen(
      (user) => add(_AuthSessionChanged(user)),
    );
  }

  final AuthRepository _repository;
  late final StreamSubscription<AuthUser?> _sessionSubscription;

  Future<void> _onEvent(AuthEvent event, Emitter<AuthState> emit) async {
    switch (event) {
      case AuthStarted():
        emit(const AuthState(status: AuthStatus.checking));
        emit(_stateForUser(_repository.currentUser));
      case SignInSubmitted(:final email, :final password):
        final normalizedEmail = email.trim();
        if (normalizedEmail.isEmpty || password.isEmpty) {
          emit(
            const AuthState(
              status: AuthStatus.failure,
              errorMessage: 'Enter your email and password to continue.',
            ),
          );
          return;
        }
        emit(const AuthState(status: AuthStatus.signingIn));
        try {
          await _repository.signInWithPassword(
            email: normalizedEmail,
            password: password,
          );
          final user = _repository.currentUser;
          if (user == null) {
            emit(
              const AuthState(
                status: AuthStatus.failure,
                errorMessage: 'Sign-in did not return an active session.',
              ),
            );
            return;
          }
          emit(_stateForUser(user));
        } on Object {
          emit(
            const AuthState(
              status: AuthStatus.failure,
              errorMessage:
                  'Unable to sign in. Check your credentials and retry.',
            ),
          );
        }
      case DemoModeRequested():
        emit(const AuthState(status: AuthStatus.demo));
      case DemoModeExited():
        emit(const AuthState(status: AuthStatus.unauthenticated));
      case SignOutRequested():
        try {
          await _repository.signOut();
          emit(const AuthState(status: AuthStatus.unauthenticated));
        } on Object {
          emit(
            const AuthState(
              status: AuthStatus.failure,
              errorMessage: 'Unable to sign out. Please try again.',
            ),
          );
        }
      case _AuthSessionChanged(:final user):
        if (user == null && state.status == AuthStatus.demo) return;
        emit(_stateForUser(user));
    }
  }

  AuthState _stateForUser(AuthUser? user) {
    return user == null
        ? const AuthState(status: AuthStatus.unauthenticated)
        : AuthState(status: AuthStatus.authenticated, user: user);
  }

  @override
  Future<void> close() async {
    await _sessionSubscription.cancel();
    await super.close();
  }
}
