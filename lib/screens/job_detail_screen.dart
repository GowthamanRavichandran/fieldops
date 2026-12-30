import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/job_bloc.dart';
import '../models/job.dart';

class JobDetailScreen extends StatelessWidget {
  const JobDetailScreen({required this.jobId, super.key});

  final String jobId;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<JobBloc, JobState>(
      listenWhen: (previous, current) =>
          current.status == JobStateStatus.failure &&
          previous.errorMessage != current.errorMessage,
      listener: (context, state) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(state.errorMessage ?? 'Unable to save job.')),
        );
      },
      builder: (context, state) {
        final matchingJobs = state.jobs.where((job) => job.id == jobId);
        if (matchingJobs.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('Job details')),
            body: const Center(child: Text('This job is no longer available.')),
          );
        }

        final job = matchingJobs.first;
        return Scaffold(
          appBar: AppBar(title: const Text('Job details'), centerTitle: false),
          body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        job.code,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF176B5B),
                          letterSpacing: 1.1,
                        ),
                      ),
                      const Spacer(),
                      _DetailStatus(status: job.status),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    job.customerName,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    job.serviceType,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(fontSize: 16),
                  ),
                  const SizedBox(height: 22),
                  _VisitCard(job: job),
                  if (job.customerNote != null) ...[
                    const SizedBox(height: 12),
                    _CustomerNote(note: job.customerNote!),
                  ],
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Job checklist',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      Text(
                        '${job.checklist.where((item) => item.isCompleted).length}/${job.checklist.length} done',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  Card(
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < job.checklist.length;
                          index++
                        )
                          _ChecklistRow(
                            item: job.checklist[index],
                            isLast: index == job.checklist.length - 1,
                            enabled: job.status == JobStatus.inProgress,
                            onChanged: () => context.read<JobBloc>().add(
                              ChecklistItemToggled(
                                job.id,
                                job.checklist[index].id,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _LocalSaveStatus(isPending: job.hasPendingChanges),
                ],
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              decoration: const BoxDecoration(
                color: Color(0xFFFAFAF7),
                border: Border(top: BorderSide(color: Color(0xFFE7EBE6))),
              ),
              child: _JobAction(job: job),
            ),
          ),
        );
      },
    );
  }
}

class _VisitCard extends StatelessWidget {
  const _VisitCard({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _VisitRow(
              icon: Icons.schedule_outlined,
              title: TimeOfDay.fromDateTime(job.scheduledAt).format(context),
              subtitle: '${job.durationMinutes} minute appointment',
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 13),
              child: Divider(height: 1, color: Color(0xFFE9EDE8)),
            ),
            _VisitRow(
              icon: Icons.location_on_outlined,
              title: 'Service address',
              subtitle: job.address,
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitRow extends StatelessWidget {
  const _VisitRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFFF0F5F1),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 19, color: const Color(0xFF397564)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _CustomerNote extends StatelessWidget {
  const _CustomerNote({required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5E7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 19, color: Color(0xFF9A6A25)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CUSTOMER NOTE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF855B21),
                    fontSize: 9,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  note,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF695331),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    required this.item,
    required this.isLast,
    required this.enabled,
    required this.onChanged,
  });

  final ChecklistItem item;
  final bool isLast;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${item.title}${item.isRequired ? ', required' : ', optional'}',
      checked: item.isCompleted,
      child: InkWell(
        onTap: enabled ? onChanged : null,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            children: [
              Row(
                children: [
                  Checkbox(
                    value: item.isCompleted,
                    onChanged: enabled ? (_) => onChanged() : null,
                    activeColor: const Color(0xFF176B5B),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      item.title,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: item.isCompleted
                            ? const Color(0xFF72817B)
                            : const Color(0xFF263B35),
                        decoration: item.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  if (item.isRequired)
                    Text(
                      'REQUIRED',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 8,
                        letterSpacing: 0.4,
                      ),
                    ),
                ],
              ),
              if (!isLast)
                const Padding(
                  padding: EdgeInsets.only(left: 44),
                  child: Divider(height: 1, color: Color(0xFFE9EDE8)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocalSaveStatus extends StatelessWidget {
  const _LocalSaveStatus({required this.isPending});

  final bool isPending;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          isPending ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined,
          size: 18,
          color: const Color(0xFF397564),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            isPending
                ? 'Changes saved on this device'
                : 'Stored on this device',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 12,
              color: const Color(0xFF397564),
            ),
          ),
        ),
      ],
    );
  }
}

class _JobAction extends StatelessWidget {
  const _JobAction({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) {
    final (label, enabled, event, icon) = switch (job.status) {
      JobStatus.scheduled => (
        'Start job',
        true,
        JobStarted(job.id),
        Icons.play_arrow_rounded,
      ),
      JobStatus.inProgress => (
        job.canComplete ? 'Complete job' : 'Complete required steps to finish',
        job.canComplete,
        JobCompleted(job.id),
        Icons.check_rounded,
      ),
      JobStatus.completed => (
        'Job completed',
        false,
        null,
        Icons.task_alt_rounded,
      ),
    };

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: enabled ? () => context.read<JobBloc>().add(event!) : null,
        icon: Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF176B5B),
          disabledBackgroundColor: const Color(0xFFE9EDE8),
          disabledForegroundColor: const Color(0xFF73817B),
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _DetailStatus extends StatelessWidget {
  const _DetailStatus({required this.status});

  final JobStatus status;

  @override
  Widget build(BuildContext context) {
    final text = switch (status) {
      JobStatus.scheduled => 'Scheduled',
      JobStatus.inProgress => 'In progress',
      JobStatus.completed => 'Completed',
    };
    final icon = switch (status) {
      JobStatus.scheduled => Icons.event_available_outlined,
      JobStatus.inProgress => Icons.play_circle_outline,
      JobStatus.completed => Icons.check_circle_outline,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF397564)),
        const SizedBox(width: 5),
        Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: const Color(0xFF397564),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
