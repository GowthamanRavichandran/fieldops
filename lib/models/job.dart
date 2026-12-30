enum JobStatus { scheduled, inProgress, completed }

class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.title,
    this.isRequired = true,
    this.isCompleted = false,
  });

  final String id;
  final String title;
  final bool isRequired;
  final bool isCompleted;

  ChecklistItem copyWith({bool? isCompleted}) {
    return ChecklistItem(
      id: id,
      title: title,
      isRequired: isRequired,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'isRequired': isRequired,
    'isCompleted': isCompleted,
  };

  factory ChecklistItem.fromJson(Map<String, dynamic> json) {
    return ChecklistItem(
      id: json['id'] as String,
      title: json['title'] as String,
      isRequired: json['isRequired'] as bool? ?? true,
      isCompleted: json['isCompleted'] as bool? ?? false,
    );
  }
}

class Job {
  const Job({
    required this.id,
    required this.code,
    required this.customerName,
    required this.serviceType,
    required this.address,
    required this.scheduledAt,
    required this.status,
    required this.checklist,
    this.durationMinutes = 60,
    this.customerNote,
    this.hasPendingChanges = false,
    this.remoteRevision = 1,
  });

  final String id;
  final String code;
  final String customerName;
  final String serviceType;
  final String address;
  final DateTime scheduledAt;
  final JobStatus status;
  final List<ChecklistItem> checklist;
  final int durationMinutes;
  final String? customerNote;
  final bool hasPendingChanges;
  final int remoteRevision;

  bool get canComplete => checklist
      .where((item) => item.isRequired)
      .every((item) => item.isCompleted);

  Job start() {
    if (status != JobStatus.scheduled) {
      throw StateError('Only scheduled jobs can be started.');
    }
    return copyWith(status: JobStatus.inProgress, hasPendingChanges: true);
  }

  Job complete() {
    if (status != JobStatus.inProgress) {
      throw StateError('Only in-progress jobs can be completed.');
    }
    if (!canComplete) {
      throw StateError('Complete all required checklist items first.');
    }
    return copyWith(status: JobStatus.completed, hasPendingChanges: true);
  }

  Job toggleChecklistItem(String itemId) {
    final itemIndex = checklist.indexWhere((item) => item.id == itemId);
    if (itemIndex == -1) {
      throw ArgumentError.value(itemId, 'itemId', 'Checklist item not found.');
    }
    final updatedChecklist = List<ChecklistItem>.of(checklist);
    final item = updatedChecklist[itemIndex];
    updatedChecklist[itemIndex] = item.copyWith(isCompleted: !item.isCompleted);
    return copyWith(checklist: updatedChecklist, hasPendingChanges: true);
  }

  Job copyWith({
    JobStatus? status,
    List<ChecklistItem>? checklist,
    bool? hasPendingChanges,
    int? remoteRevision,
  }) {
    return Job(
      id: id,
      code: code,
      customerName: customerName,
      serviceType: serviceType,
      address: address,
      scheduledAt: scheduledAt,
      status: status ?? this.status,
      checklist: checklist ?? this.checklist,
      durationMinutes: durationMinutes,
      customerNote: customerNote,
      hasPendingChanges: hasPendingChanges ?? this.hasPendingChanges,
      remoteRevision: remoteRevision ?? this.remoteRevision,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'code': code,
    'customerName': customerName,
    'serviceType': serviceType,
    'address': address,
    'scheduledAt': scheduledAt.toIso8601String(),
    'status': status.name,
    'checklist': checklist.map((item) => item.toJson()).toList(),
    'durationMinutes': durationMinutes,
    'customerNote': customerNote,
    'hasPendingChanges': hasPendingChanges,
    'remoteRevision': remoteRevision,
  };

  factory Job.fromJson(Map<String, dynamic> json) {
    return Job(
      id: json['id'] as String,
      code: json['code'] as String,
      customerName: json['customerName'] as String,
      serviceType: json['serviceType'] as String,
      address: json['address'] as String,
      scheduledAt: DateTime.parse(json['scheduledAt'] as String),
      status: JobStatus.values.byName(json['status'] as String),
      checklist: (json['checklist'] as List<dynamic>)
          .map((item) => ChecklistItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      durationMinutes: json['durationMinutes'] as int? ?? 60,
      customerNote: json['customerNote'] as String?,
      hasPendingChanges: json['hasPendingChanges'] as bool? ?? false,
      remoteRevision: json['remoteRevision'] as int? ?? 1,
    );
  }
}
