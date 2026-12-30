import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/job_bloc.dart';
import '../bloc/job_evidence_bloc.dart';
import '../data/job_evidence.dart';
import '../data/job_repository.dart';
import '../screens/jobs_screen.dart';
import 'auth_bloc.dart';
import 'auth_repository.dart';
import 'sign_in_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({
    required this.authRepository,
    required this.demoRepository,
    required this.remoteJobRepository,
    super.key,
  });

  final AuthRepository authRepository;
  final JobRepository demoRepository;
  final JobRepository? remoteJobRepository;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => AuthBloc(authRepository)..add(const AuthStarted()),
      child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          return switch (state.status) {
            AuthStatus.checking || AuthStatus.initial => const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
            AuthStatus.authenticated =>
              remoteJobRepository == null
                  ? const _RemoteUnavailable()
                  : JobWorkspace(
                      repository: remoteJobRepository!,
                      onSignOut: () => context.read<AuthBloc>().add(
                        const SignOutRequested(),
                      ),
                    ),
            AuthStatus.demo => JobWorkspace(
              repository: demoRepository,
              onSignOut: () =>
                  context.read<AuthBloc>().add(const DemoModeExited()),
            ),
            AuthStatus.unauthenticated ||
            AuthStatus.signingIn ||
            AuthStatus.failure => SignInScreen(
              errorMessage: state.errorMessage,
              isSubmitting: state.status == AuthStatus.signingIn,
            ),
          };
        },
      ),
    );
  }
}

class JobWorkspace extends StatelessWidget {
  const JobWorkspace({required this.repository, this.onSignOut, super.key});

  final JobRepository repository;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final evidenceRepository = repository;
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => JobBloc(repository)..add(const JobsRequested()),
        ),
        if (evidenceRepository is JobEvidenceRepository)
          BlocProvider(
            create: (_) =>
                JobEvidenceBloc(evidenceRepository as JobEvidenceRepository),
          ),
      ],
      child: JobsScreen(onSignOut: onSignOut),
    );
  }
}

class AuthSetupFallback extends StatefulWidget {
  const AuthSetupFallback({
    required this.message,
    required this.demoRepository,
    super.key,
  });

  final String message;
  final JobRepository demoRepository;

  @override
  State<AuthSetupFallback> createState() => _AuthSetupFallbackState();
}

class _AuthSetupFallbackState extends State<AuthSetupFallback> {
  bool _continueInDemo = false;

  @override
  Widget build(BuildContext context) {
    if (_continueInDemo) {
      return JobWorkspace(repository: widget.demoRepository);
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Supabase setup needed',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(widget.message),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => setState(() => _continueInDemo = true),
                      child: const Text('Continue with local demo'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RemoteUnavailable extends StatelessWidget {
  const _RemoteUnavailable();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Authenticated job access is not configured.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () =>
                    context.read<AuthBloc>().add(const SignOutRequested()),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
