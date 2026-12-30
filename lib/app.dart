import 'package:flutter/material.dart';

import 'auth/auth_gate.dart';
import 'auth/auth_repository.dart';
import 'data/job_repository.dart';

class FieldOpsApp extends StatelessWidget {
  const FieldOpsApp({
    super.key,
    this.jobRepository,
    this.authRepository,
    this.authenticatedJobRepository,
    this.configurationError,
  });

  final JobRepository? jobRepository;
  final AuthRepository? authRepository;
  final JobRepository? authenticatedJobRepository;
  final String? configurationError;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF173532);
    const green = Color(0xFF176B5B);

    return MaterialApp(
      title: 'FieldOps',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          brightness: Brightness.light,
          surface: const Color(0xFFFAFAF7),
        ),
        scaffoldBackgroundColor: const Color(0xFFFAFAF7),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFAFAF7),
          foregroundColor: ink,
          surfaceTintColor: Colors.transparent,
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            color: ink,
            fontSize: 30,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            height: 1.12,
          ),
          titleLarge: TextStyle(
            color: ink,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
          ),
          titleMedium: TextStyle(
            color: ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: TextStyle(
            color: Color(0xFF596A66),
            fontSize: 14,
            height: 1.4,
          ),
          labelSmall: TextStyle(
            color: Color(0xFF687873),
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE7EBE6)),
          ),
          margin: EdgeInsets.zero,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xFFDCEFE7),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            return TextStyle(
              color: states.contains(WidgetState.selected)
                  ? green
                  : const Color(0xFF71807B),
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
            );
          }),
        ),
      ),
      home: _home,
    );
  }

  Widget get _home {
    final demoRepository = jobRepository ?? LocalJobRepository();
    if (configurationError case final message?) {
      return AuthSetupFallback(
        message: message,
        demoRepository: demoRepository,
      );
    }
    if (authRepository case final repository?) {
      return AuthGate(
        authRepository: repository,
        demoRepository: demoRepository,
        remoteJobRepository: authenticatedJobRepository,
      );
    }
    return JobWorkspace(repository: demoRepository);
  }
}
