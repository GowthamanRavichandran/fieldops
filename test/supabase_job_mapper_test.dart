import 'package:fieldops_flutter/data/supabase_job_mapper.dart';
import 'package:fieldops_flutter/models/job.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps remote rows and preserves checklist order', () {
    final jobs = SupabaseJobMapper.fromRows(
      jobRows: [
        {
          'id': 'job-1',
          'code': 'FO-0001',
          'customer_name': 'Northstar Dental',
          'service_type': 'Inspection',
          'address': '24 Market Street',
          'scheduled_at': '2026-12-30T09:00:00.000Z',
          'duration_minutes': 75,
          'status': 'inProgress',
          'customer_note': null,
        },
      ],
      checklistRows: [
        {
          'id': 'second',
          'job_id': 'job-1',
          'title': 'Second check',
          'is_required': false,
          'is_completed': false,
          'sort_order': 1,
        },
        {
          'id': 'first',
          'job_id': 'job-1',
          'title': 'First check',
          'is_required': true,
          'is_completed': true,
          'sort_order': 0,
        },
      ],
    );

    expect(jobs.single.status, JobStatus.inProgress);
    expect(jobs.single.hasPendingChanges, isFalse);
    expect(jobs.single.checklist.map((item) => item.title), [
      'First check',
      'Second check',
    ]);
  });

  test('returns an empty result when the technician has no assigned jobs', () {
    expect(
      SupabaseJobMapper.fromRows(jobRows: const [], checklistRows: const []),
      isEmpty,
    );
  });
}
