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

const clinicPageSize = 20;

bool hasAnotherPage(int count) => count == clinicPageSize;
