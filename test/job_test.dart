import 'package:fieldops_flutter/models/job.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Job workflow', () {
    test('starts a scheduled job', () {
      final job = Job(
        id: 'job-1',
        code: 'FO-1042',
        customerName: 'Northstar Dental',
        serviceType: 'Equipment inspection',
        address: '24 Market Street',
        scheduledAt: DateTime(2026, 12, 30, 9),
        status: JobStatus.scheduled,
        checklist: const [],
      );

      expect(job.start().status, JobStatus.inProgress);
    });

    test('does not complete while required checklist items remain', () {
      final job = Job(
        id: 'job-1',
        code: 'FO-1042',
        customerName: 'Northstar Dental',
        serviceType: 'Equipment inspection',
        address: '24 Market Street',
        scheduledAt: DateTime(2026, 12, 30, 9),
        status: JobStatus.inProgress,
        checklist: const [
          ChecklistItem(id: 'safety', title: 'Complete safety check'),
        ],
      );

      expect(job.canComplete, isFalse);
      expect(job.complete, throwsStateError);
    });

    test('completes when required checklist items are done', () {
      final job = Job(
        id: 'job-1',
        code: 'FO-1042',
        customerName: 'Northstar Dental',
        serviceType: 'Equipment inspection',
        address: '24 Market Street',
        scheduledAt: DateTime(2026, 12, 30, 9),
        status: JobStatus.inProgress,
        checklist: const [
          ChecklistItem(
            id: 'safety',
            title: 'Complete safety check',
            isCompleted: true,
          ),
        ],
      );

      expect(job.complete().status, JobStatus.completed);
    });
  });
}
