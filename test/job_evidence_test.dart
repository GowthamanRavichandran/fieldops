import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fieldops_flutter/data/app_database.dart';
import 'package:fieldops_flutter/data/evidence_photo_validator.dart';
import 'package:fieldops_flutter/data/job_evidence.dart';
import 'package:fieldops_flutter/data/job_repository.dart';
import 'package:fieldops_flutter/models/job.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'accepts supported image signatures and rejects mismatched MIME types',
    () {
      expect(
        EvidencePhotoValidator.validate(
          Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
          declaredContentType: 'image/jpeg',
        ),
        'image/jpeg',
      );
      expect(
        () => EvidencePhotoValidator.validate(
          Uint8List.fromList([0xFF, 0xD8, 0xFF]),
          declaredContentType: 'image/png',
        ),
        throwsFormatException,
      );
    },
  );

  test('rejects unsupported image data and files larger than five MiB', () {
    expect(
      () => EvidencePhotoValidator.validate(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
    expect(
      () => EvidencePhotoValidator.validate(
        Uint8List(EvidencePhotoValidator.maxBytes + 1),
      ),
      throwsFormatException,
    );
  });

  test(
    'persists technician notes and photo files across database reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'fieldops-evidence-',
      );
      final imageDirectory = Directory('${directory.path}/photos');
      final file = File('${directory.path}/jobs.sqlite');
      var database = AppDatabase(NativeDatabase(file));

      try {
        var repository = LocalJobRepository(
          database: database,
          ownerUserId: 'user-1',
          evidenceDirectory: imageDirectory,
        );
        final job = _job();
        await repository.saveJobs([job]);
        final note = await repository.addNoteEvidence(
          job.id,
          '  Filter replaced  ',
        );
        final photo = await repository.addPhotoEvidence(
          job.id,
          bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
          declaredContentType: 'image/jpeg',
        );
        await database.close();

        database = AppDatabase(NativeDatabase(file));
        repository = LocalJobRepository(
          database: database,
          ownerUserId: 'user-1',
          evidenceDirectory: imageDirectory,
        );
        final evidence = await repository.evidenceForJob(job.id);
        final restoredNote = evidence.singleWhere(
          (record) => record.id == note.id,
        );
        final restoredPhoto = evidence.singleWhere(
          (record) => record.id == photo.id,
        );

        expect(restoredNote.note, 'Filter replaced');
        expect(restoredNote.status, EvidenceSyncStatus.queued);
        expect(restoredPhoto.contentType, 'image/jpeg');
        expect(restoredPhoto.status, EvidenceSyncStatus.queued);
        expect(await File(restoredPhoto.localPath!).exists(), isTrue);
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'rejects blank notes and evidence for jobs outside the active account',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final owner = LocalJobRepository(
        database: database,
        ownerUserId: 'user-1',
      );
      final otherUser = LocalJobRepository(
        database: database,
        ownerUserId: 'user-2',
      );
      final job = _job();
      await owner.saveJobs([job]);

      await expectLater(
        owner.addNoteEvidence(job.id, '   '),
        throwsFormatException,
      );
      await expectLater(
        otherUser.addNoteEvidence(job.id, 'Not assigned'),
        throwsA(isA<StateError>()),
      );
      expect(await owner.evidenceForJob(job.id), isEmpty);
    },
  );
}

Job _job() => Job(
  id: 'evidence-job',
  code: 'FO-EVIDENCE',
  customerName: 'Evidence Customer',
  serviceType: 'Inspection',
  address: '6 Evidence Street',
  scheduledAt: DateTime(2026, 12, 30),
  status: JobStatus.scheduled,
  checklist: const [],
);
