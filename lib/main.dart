import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'auth/supabase_auth_repository.dart';
import 'data/supabase_job_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const publishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  if (url.isEmpty && publishableKey.isEmpty) {
    runApp(const FieldOpsApp());
    return;
  }
  if (url.isEmpty || publishableKey.isEmpty) {
    runApp(
      const FieldOpsApp(
        configurationError:
            'Set both SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY to enable sign-in.',
      ),
    );
    return;
  }

  try {
    await Supabase.initialize(url: url, publishableKey: publishableKey);
  } on Exception {
    runApp(
      const FieldOpsApp(
        configurationError:
            'Supabase could not be initialized. Check the local app configuration.',
      ),
    );
    return;
  }

  final client = Supabase.instance.client;
  runApp(
    FieldOpsApp(
      authRepository: SupabaseAuthRepository(client),
      authenticatedJobRepository: SupabaseJobRepository(client),
    ),
  );
}
