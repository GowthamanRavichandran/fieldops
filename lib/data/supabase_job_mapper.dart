import '../models/job.dart';

class SupabaseJobMapper {
  const SupabaseJobMapper._();

  static Job fromSnapshot(Map<String, dynamic> snapshot) {
    final checklist = snapshot['checklist'];
    if (checklist is! List) {
      throw const FormatException(
        'Supabase returned an invalid job checklist.',
      );
    }
    return fromRows(
      jobRows: [snapshot],
      checklistRows: checklist.map((row) {
        if (row is! Map) {
          throw const FormatException(
            'Supabase returned an invalid checklist item.',
          );
        }
        return Map<String, dynamic>.from(row);
      }).toList(),
    ).single;
  }

  static List<Job> fromRows({
    required List<Map<String, dynamic>> jobRows,
    required List<Map<String, dynamic>> checklistRows,
  }) {
    final checklistByJob = <String, List<(int, ChecklistItem)>>{};
    for (final row in checklistRows) {
      final item = ChecklistItem(
        id: row['id'] as String,
        title: row['title'] as String,
        isRequired: row['is_required'] as bool,
        isCompleted: row['is_completed'] as bool,
      );
      checklistByJob.putIfAbsent(row['job_id'] as String, () => []).add((
        row['sort_order'] as int,
        item,
      ));
    }

    return jobRows.map((row) {
      final checklist = checklistByJob[row['id'] as String] ?? [];
      checklist.sort((left, right) {
        final byPosition = left.$1.compareTo(right.$1);
        return byPosition != 0 ? byPosition : left.$2.id.compareTo(right.$2.id);
      });
      return Job(
        id: row['id'] as String,
        code: row['code'] as String,
        customerName: row['customer_name'] as String,
        serviceType: row['service_type'] as String,
        address: row['address'] as String,
        scheduledAt: DateTime.parse(row['scheduled_at'] as String).toLocal(),
        durationMinutes: row['duration_minutes'] as int,
        status: JobStatus.values.byName(row['status'] as String),
        customerNote: row['customer_note'] as String?,
        hasPendingChanges: false,
        remoteRevision: row['revision'] as int? ?? 1,
        checklist: List.unmodifiable(checklist.map((entry) => entry.$2)),
      );
    }).toList();
  }
}
