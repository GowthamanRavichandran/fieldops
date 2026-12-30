import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/job_bloc.dart';
import '../models/job.dart';
import 'job_detail_screen.dart';

class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key, this.onSignOut});

  final VoidCallback? onSignOut;

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  int _destination = 0;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<JobBloc, JobState>(
      builder: (context, state) {
        final jobs = _visibleJobs(state.jobs);
        return Scaffold(
          body: SafeArea(
            child: state.status == JobStateStatus.loading && state.jobs.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    children: [
                      _BrandHeader(onSignOut: widget.onSignOut),
                      const SizedBox(height: 26),
                      Text(
                        _greeting(),
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 7),
                      Text(
                        _formattedDate(DateTime.now()),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                      const _OfflineNotice(),
                      const SizedBox(height: 18),
                      _DaySummary(jobs: state.jobs),
                      const SizedBox(height: 28),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text(
                              _sectionTitle,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          Text(
                            '${jobs.length} ${jobs.length == 1 ? 'job' : 'jobs'}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (state.errorMessage != null) ...[
                        _ErrorNotice(message: state.errorMessage!),
                        const SizedBox(height: 12),
                      ],
                      if (jobs.isEmpty)
                        const _EmptyJobs()
                      else
                        ...jobs.map(
                          (job) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _JobCard(
                              job: job,
                              onTap: () => _openJob(context, job),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _destination,
            onDestinationSelected: (index) {
              setState(() => _destination = index);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.today_outlined),
                selectedIcon: Icon(Icons.today),
                label: 'Today',
              ),
              NavigationDestination(
                icon: Icon(Icons.view_list_outlined),
                selectedIcon: Icon(Icons.view_list),
                label: 'All jobs',
              ),
              NavigationDestination(
                icon: Icon(Icons.task_alt_outlined),
                selectedIcon: Icon(Icons.task_alt),
                label: 'Completed',
              ),
            ],
          ),
        );
      },
    );
  }

  String get _sectionTitle => switch (_destination) {
    1 => 'All assigned jobs',
    2 => 'Completed work',
    _ => "Today's route",
  };

  List<Job> _visibleJobs(List<Job> allJobs) {
    return switch (_destination) {
      1 => allJobs,
      2 => allJobs.where((job) => job.status == JobStatus.completed).toList(),
      _ => allJobs.where((job) {
        final scheduled = job.scheduledAt;
        final now = DateTime.now();
        return scheduled.year == now.year &&
            scheduled.month == now.month &&
            scheduled.day == now.day;
      }).toList(),
    };
  }

  void _openJob(BuildContext context, Job job) {
    final bloc = context.read<JobBloc>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: JobDetailScreen(jobId: job.id),
        ),
      ),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning, Alex';
    if (hour < 17) return 'Good afternoon, Alex';
    return 'Good evening, Alex';
  }

  String _formattedDate(DateTime date) {
    const weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    const months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    return '${weekdays[date.weekday - 1]}  ·  ${months[date.month - 1]} ${date.day}';
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({this.onSignOut});

  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFF176B5B),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.handyman_outlined,
            color: Colors.white,
            size: 21,
          ),
        ),
        const SizedBox(width: 11),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'FIELDOPS',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 14,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'TECHNICIAN WORKSPACE',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(fontSize: 9, letterSpacing: 0.7),
            ),
          ],
        ),
        const Spacer(),
        if (onSignOut == null)
          const CircleAvatar(
            radius: 19,
            backgroundColor: Color(0xFFE6EEE8),
            child: Text(
              'A',
              style: TextStyle(
                color: Color(0xFF176B5B),
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else
          IconButton(
            onPressed: onSignOut,
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
          ),
      ],
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF4EE),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        children: [
          Icon(Icons.cloud_done_outlined, color: Color(0xFF176B5B), size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Saved on this device',
              style: TextStyle(
                color: Color(0xFF245B4D),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            'OFFLINE READY',
            style: TextStyle(
              color: Color(0xFF397564),
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _DaySummary extends StatelessWidget {
  const _DaySummary({required this.jobs});

  final List<Job> jobs;

  @override
  Widget build(BuildContext context) {
    final inProgress = jobs.where((job) => job.status == JobStatus.inProgress);
    final next = jobs
        .where((job) => job.status != JobStatus.completed)
        .firstOrNull;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: _SummaryMetric(
                icon: Icons.route_outlined,
                label: 'ASSIGNED',
                value: '${jobs.length}',
              ),
            ),
            Container(width: 1, height: 40, color: const Color(0xFFE8ECE7)),
            Expanded(
              child: _SummaryMetric(
                icon: Icons.play_circle_outline,
                label: 'IN PROGRESS',
                value: '${inProgress.length}',
              ),
            ),
            Container(width: 1, height: 40, color: const Color(0xFFE8ECE7)),
            Expanded(
              child: _SummaryMetric(
                icon: Icons.schedule_outlined,
                label: 'NEXT VISIT',
                value: next == null
                    ? '—'
                    : TimeOfDay.fromDateTime(next.scheduledAt).format(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF5C7B70)),
        const SizedBox(height: 6),
        Text(
          value,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontSize: 16),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 8),
        ),
      ],
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job, required this.onTap});

  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    TimeOfDay.fromDateTime(job.scheduledAt).format(context),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: const Color(0xFF176B5B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '·  ${job.durationMinutes} min',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const Spacer(),
                  _StatusChip(status: job.status),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                job.customerName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 3),
              Text(
                job.serviceType,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 11),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    color: Color(0xFF82918A),
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      job.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(fontSize: 12),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Color(0xFF82918A),
                    size: 14,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final JobStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color, background) = switch (status) {
      JobStatus.scheduled => (
        'SCHEDULED',
        const Color(0xFF536C88),
        const Color(0xFFEDF2F7),
      ),
      JobStatus.inProgress => (
        'IN PROGRESS',
        const Color(0xFF986523),
        const Color(0xFFFFF3DC),
      ),
      JobStatus.completed => (
        'COMPLETED',
        const Color(0xFF287054),
        const Color(0xFFE8F4EB),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.35,
        ),
      ),
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFEDEA),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          message,
          style: const TextStyle(color: Color(0xFF9A3D33), fontSize: 13),
        ),
      ),
    );
  }
}

class _EmptyJobs extends StatelessWidget {
  const _EmptyJobs();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 18),
      child: Column(
        children: [
          const Icon(
            Icons.task_alt_outlined,
            size: 38,
            color: Color(0xFF65917D),
          ),
          const SizedBox(height: 12),
          Text(
            'Nothing here yet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 5),
          Text(
            'Completed jobs will show up here.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
