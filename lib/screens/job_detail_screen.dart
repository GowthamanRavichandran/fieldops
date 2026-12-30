import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../bloc/job_bloc.dart';
import '../bloc/job_evidence_bloc.dart';
import '../data/job_evidence.dart';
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
                  _JobEvidenceSection(jobId: job.id),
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

class _JobEvidenceSection extends StatefulWidget {
  const _JobEvidenceSection({required this.jobId});

  final String jobId;

  @override
  State<_JobEvidenceSection> createState() => _JobEvidenceSectionState();
}

class _JobEvidenceSectionState extends State<_JobEvidenceSection> {
  final _noteController = TextEditingController();
  final _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    context.read<JobEvidenceBloc>().add(JobEvidenceRequested(widget.jobId));
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<JobEvidenceBloc, JobEvidenceState>(
      builder: (context, state) {
        final bloc = context.read<JobEvidenceBloc>();
        final canRetry =
            bloc.canSyncEvidence &&
            state.items.any(
              (item) => item.status != EvidenceSyncStatus.uploaded,
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Job evidence', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 5),
            Text(
              'Add a work note or a photo. Evidence is kept on this device until it syncs.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLength: 2000,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Technician note',
                hintText: 'Describe the work completed or a follow-up needed',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: state.isSaving ? null : _saveNote,
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('Save note'),
                ),
                OutlinedButton.icon(
                  onPressed: state.isSaving ? null : _pickPhoto,
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Add photo'),
                ),
                if (canRetry)
                  TextButton.icon(
                    onPressed: state.isSaving
                        ? null
                        : () =>
                              bloc.add(JobEvidenceRetryRequested(widget.jobId)),
                    icon: const Icon(Icons.sync),
                    label: const Text('Retry uploads'),
                  ),
              ],
            ),
            if (state.errorMessage != null) ...[
              const SizedBox(height: 8),
              _EvidenceError(message: state.errorMessage!),
            ],
            if (state.isLoading && state.items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text('No notes or photos added yet.'),
              )
            else ...[
              const SizedBox(height: 10),
              for (final item in state.items) _EvidenceTile(item: item),
            ],
          ],
        );
      },
    );
  }

  void _saveNote() {
    final note = _noteController.text.trim();
    if (note.isEmpty) return;
    context.read<JobEvidenceBloc>().add(JobNoteAdded(widget.jobId, note));
    _noteController.clear();
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      context.read<JobEvidenceBloc>().add(
        JobPhotoAdded(
          widget.jobId,
          bytes: bytes,
          declaredContentType: file.mimeType,
        ),
      );
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the photo library.')),
      );
    }
  }
}

class _EvidenceTile extends StatelessWidget {
  const _EvidenceTile({required this.item});

  final JobEvidence item;

  @override
  Widget build(BuildContext context) {
    final statusLabel = switch (item.status) {
      EvidenceSyncStatus.queued => 'Saved on this device',
      EvidenceSyncStatus.uploaded => 'Uploaded securely',
      EvidenceSyncStatus.failed => 'Upload failed · saved on this device',
    };
    final statusIcon = switch (item.status) {
      EvidenceSyncStatus.queued => Icons.cloud_upload_outlined,
      EvidenceSyncStatus.uploaded => Icons.cloud_done_outlined,
      EvidenceSyncStatus.failed => Icons.cloud_off_outlined,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.kind == EvidenceKind.photo)
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: item.localPath == null
                      ? const Icon(
                          Icons.image_outlined,
                          color: Color(0xFF73817B),
                        )
                      : Image.file(
                          File(item.localPath!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.broken_image_outlined,
                            color: Color(0xFF73817B),
                          ),
                        ),
                ),
              )
            else
              const Icon(
                Icons.sticky_note_2_outlined,
                color: Color(0xFF397564),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.note case final note?)
                    Text(note, style: Theme.of(context).textTheme.bodyMedium)
                  else
                    Text(
                      'Photo evidence',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        statusIcon,
                        size: 15,
                        color: const Color(0xFF397564),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          statusLabel,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EvidenceError extends StatelessWidget {
  const _EvidenceError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Text(message, style: const TextStyle(color: Color(0xFF9A3D33))),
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
