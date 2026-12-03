class Patient {
  const Patient({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.birthDate,
    this.phone,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String birthDate;
  final String? phone;

  String get fullName => '$firstName $lastName';

  factory Patient.fromJson(Map<String, dynamic> json) {
    return Patient(
      id: json['id'] as String,
      firstName: json['first_name'] as String,
      lastName: json['last_name'] as String,
      birthDate: json['birth_date'] as String,
      phone: json['phone'] as String?,
    );
  }
}

class Doctor {
  const Doctor({required this.objectId, this.displayName});

  final String objectId;
  final String? displayName;

  String get label {
    final name = displayName?.trim();
    if (name == null || name.isEmpty) return objectId;
    return name;
  }

  factory Doctor.fromJson(Map<String, dynamic> json) {
    return Doctor(
      objectId: json['object_id'] as String,
      displayName: json['display_name'] as String?,
    );
  }
}

class Appointment {
  const Appointment({
    required this.id,
    required this.patientId,
    required this.doctorObjectId,
    required this.startsAt,
    required this.endsAt,
    required this.status,
  });

  final String id;
  final String patientId;
  final String doctorObjectId;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status;

  bool get isScheduled => status == 'scheduled';

  factory Appointment.fromJson(Map<String, dynamic> json) {
    return Appointment(
      id: json['id'] as String,
      patientId: json['patient_id'] as String,
      doctorObjectId: json['doctor_object_id'] as String,
      startsAt: DateTime.parse(json['starts_at'] as String),
      endsAt: DateTime.parse(json['ends_at'] as String),
      status: json['status'] as String,
    );
  }
}

class AppUser {
  const AppUser({
    required this.objectId,
    required this.isActive,
    required this.isDoctor,
    this.displayName,
    this.lastSeenAt,
  });

  final String objectId;
  final String? displayName;
  final bool isActive;
  final bool isDoctor;
  final DateTime? lastSeenAt;

  String get label {
    final name = displayName?.trim();
    if (name == null || name.isEmpty) return objectId;
    return name;
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final seen = json['last_seen_at'];
    return AppUser(
      objectId: json['object_id'] as String,
      displayName: json['display_name'] as String?,
      isActive: json['is_active'] as bool,
      isDoctor: json['is_doctor'] as bool,
      lastSeenAt: seen is String ? DateTime.parse(seen) : null,
    );
  }
}

class Assignment {
  const Assignment({
    required this.patientId,
    required this.doctorObjectId,
    required this.assignedByObjectId,
    required this.assignedAt,
  });

  final String patientId;
  final String doctorObjectId;
  final String assignedByObjectId;
  final DateTime assignedAt;

  factory Assignment.fromJson(Map<String, dynamic> json) {
    return Assignment(
      patientId: json['patient_id'] as String,
      doctorObjectId: json['doctor_object_id'] as String,
      assignedByObjectId: json['assigned_by_object_id'] as String,
      assignedAt: DateTime.parse(json['assigned_at'] as String),
    );
  }
}

class ClinicalNote {
  const ClinicalNote({
    required this.id,
    required this.patientId,
    required this.authorObjectId,
    required this.content,
    required this.effectiveContent,
    required this.revisionNumber,
    required this.createdAt,
  });

  final String id;
  final String patientId;
  final String authorObjectId;
  final String content;
  final String effectiveContent;
  final int revisionNumber;
  final DateTime createdAt;

  bool get hasCorrection => effectiveContent != content || revisionNumber > 0;

  factory ClinicalNote.fromJson(Map<String, dynamic> json) {
    final content = json['content'] as String;
    final effective = json['effective_content'];
    final revision = json['revision_number'];
    return ClinicalNote(
      id: json['id'] as String,
      patientId: json['patient_id'] as String,
      authorObjectId: json['author_object_id'] as String,
      content: content,
      effectiveContent: effective is String ? effective : content,
      revisionNumber: revision is int ? revision : 0,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class NoteCorrection {
  const NoteCorrection({
    required this.id,
    required this.noteId,
    required this.revisionNumber,
    required this.authorObjectId,
    required this.content,
    required this.reason,
    required this.createdAt,
  });

  final String id;
  final String noteId;
  final int revisionNumber;
  final String authorObjectId;
  final String content;
  final String reason;
  final DateTime createdAt;

  factory NoteCorrection.fromJson(Map<String, dynamic> json) {
    final revision = json['revision_number'];
    return NoteCorrection(
      id: json['id'] as String,
      noteId: json['note_id'] as String,
      revisionNumber: revision is int ? revision : 0,
      authorObjectId: json['author_object_id'] as String,
      content: json['content'] as String,
      reason: json['reason'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class AuditEvent {
  const AuditEvent({
    required this.id,
    required this.action,
    required this.resourceType,
    required this.outcome,
    required this.createdAt,
    this.actorObjectId,
    this.resourceId,
    this.relatedObjectId,
  });

  final int id;
  final String? actorObjectId;
  final String action;
  final String resourceType;
  final String? resourceId;
  final String outcome;
  final DateTime createdAt;
  final String? relatedObjectId;

  String get outcomeLabel {
    return switch (outcome) {
      'success' => 'Correcto',
      'denied' => 'Denegado',
      'error' => 'Error',
      _ => outcome,
    };
  }

  String get actorLabel {
    final actor = actorObjectId?.trim();
    if (actor == null || actor.isEmpty) return 'Sin actor';
    return actor;
  }

  factory AuditEvent.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    return AuditEvent(
      id: id is int ? id : int.parse('$id'),
      actorObjectId: json['actor_object_id'] as String?,
      action: json['action'] as String,
      resourceType: json['resource_type'] as String,
      resourceId: json['resource_id'] as String?,
      outcome: json['outcome'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      relatedObjectId: json['related_object_id'] as String?,
    );
  }
}

const clinicPageSize = 20;

bool hasAnotherPage(int count) => count == clinicPageSize;
