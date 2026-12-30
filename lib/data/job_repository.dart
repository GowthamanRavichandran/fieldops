import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/job.dart';

abstract interface class JobRepository {
  Future<List<Job>> loadJobs();
  Future<void> saveJobs(List<Job> jobs);
}

class LocalJobRepository implements JobRepository {
  static const _storageKey = 'fieldops.jobs.v1';

  @override
  Future<List<Job>> loadJobs() async {
    final preferences = await SharedPreferences.getInstance();
    final storedJobs = preferences.getString(_storageKey);
    if (storedJobs == null) {
      final jobs = _demoJobs();
      await saveJobs(jobs);
      return jobs;
    }

    final decoded = jsonDecode(storedJobs) as List<dynamic>;
    return decoded
        .map((item) => Job.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  @override
  Future<void> saveJobs(List<Job> jobs) async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = jsonEncode(jobs.map((job) => job.toJson()).toList());
    final saved = await preferences.setString(_storageKey, encoded);
    if (!saved) {
      throw StateError('Could not save jobs on this device.');
    }
  }

  List<Job> _demoJobs() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return [
      Job(
        id: 'job-1042',
        code: 'FO-1042',
        customerName: 'Northstar Dental',
        serviceType: 'Equipment inspection',
        address: '24 Market Street, Downtown',
        scheduledAt: today.add(const Duration(hours: 9)),
        durationMinutes: 75,
        status: JobStatus.scheduled,
        customerNote: 'Use the side entrance beside the pharmacy.',
        checklist: const [
          ChecklistItem(id: 'safety', title: 'Complete safety check'),
          ChecklistItem(id: 'inspect', title: 'Inspect equipment'),
          ChecklistItem(id: 'report', title: 'Share findings with customer'),
        ],
      ),
      Job(
        id: 'job-1048',
        code: 'FO-1048',
        customerName: 'Pine & Co. Workspace',
        serviceType: 'Network installation',
        address: '8 Riverside Avenue, West End',
        scheduledAt: today.add(const Duration(hours: 11, minutes: 30)),
        durationMinutes: 90,
        status: JobStatus.inProgress,
        checklist: const [
          ChecklistItem(
            id: 'safety',
            title: 'Complete safety check',
            isCompleted: true,
          ),
          ChecklistItem(id: 'install', title: 'Install network equipment'),
          ChecklistItem(id: 'test', title: 'Test customer connection'),
        ],
      ),
      Job(
        id: 'job-1051',
        code: 'FO-1051',
        customerName: 'Oakline Coffee',
        serviceType: 'Preventive maintenance',
        address: '51 Garden Road, Old Town',
        scheduledAt: today.add(const Duration(hours: 14, minutes: 15)),
        durationMinutes: 60,
        status: JobStatus.scheduled,
        checklist: const [
          ChecklistItem(id: 'clean', title: 'Clean service components'),
          ChecklistItem(id: 'test', title: 'Run performance test'),
        ],
      ),
    ];
  }
}
