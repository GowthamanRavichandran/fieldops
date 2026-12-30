import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/job.dart';
import 'job_repository.dart';
import 'supabase_job_mapper.dart';

class SupabaseJobRepository implements JobRepository {
  const SupabaseJobRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Job>> loadJobs() async {
    final jobRows = _asRows(
      await _client.from('jobs').select().order('scheduled_at'),
    );
    if (jobRows.isEmpty) return [];

    final checklistRows = _asRows(
      await _client.from('checklist_items').select().order('sort_order'),
    );
    return SupabaseJobMapper.fromRows(
      jobRows: jobRows,
      checklistRows: checklistRows,
    );
  }

  @override
  Future<void> saveJobs(List<Job> jobs) async {
    for (final job in jobs.where((job) => job.hasPendingChanges)) {
      for (final item in job.checklist) {
        final updatedItems = await _client
            .from('checklist_items')
            .update({'is_completed': item.isCompleted})
            .eq('job_id', job.id)
            .eq('id', item.id)
            .select('id');
        if (updatedItems.isEmpty) {
          throw StateError(
            'A checklist item is unavailable or not assigned to this user.',
          );
        }
      }

      final updatedJobs = await _client
          .from('jobs')
          .update({'status': job.status.name})
          .eq('id', job.id)
          .select('id');
      if (updatedJobs.isEmpty) {
        throw StateError(
          'The job is unavailable or not assigned to this user.',
        );
      }
    }
  }

  List<Map<String, dynamic>> _asRows(dynamic data) {
    if (data is! List) {
      throw const FormatException(
        'Supabase returned an invalid row collection.',
      );
    }
    return data.map((row) {
      if (row is! Map) {
        throw const FormatException('Supabase returned an invalid row.');
      }
      return Map<String, dynamic>.from(row);
    }).toList();
  }
}
