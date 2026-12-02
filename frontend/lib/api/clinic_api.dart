import '../models/clinic_records.dart';
import 'api_client.dart';
import 'api_time.dart';

class ClinicApi {
  ClinicApi(this.client);

  final ApiClient client;

  Future<List<Patient>> listPatients({int offset = 0}) {
    return _list('/patients', offset, (json) => Patient.fromJson(json));
  }

  Future<Patient> createPatient({
    required String firstName,
    required String lastName,
    required String birthDate,
    String? phone,
  }) async {
    final body = <String, dynamic>{
      'first_name': firstName.trim(),
      'last_name': lastName.trim(),
      'birth_date': birthDate,
    };
    final trimmedPhone = phone?.trim();
    if (trimmedPhone != null && trimmedPhone.isNotEmpty) {
      body['phone'] = trimmedPhone;
    }
    final json = await client.sendJson('POST', '/patients', body: body);
    return Patient.fromJson(json);
  }

  Future<Patient> updatePatient(
    String id, {
    String? firstName,
    String? lastName,
    String? birthDate,
    String? phone,
    bool clearPhone = false,
  }) async {
    final body = <String, dynamic>{};
    if (firstName != null) body['first_name'] = firstName.trim();
    if (lastName != null) body['last_name'] = lastName.trim();
    if (birthDate != null) body['birth_date'] = birthDate;
    if (clearPhone) {
      body['phone'] = null;
    } else if (phone != null && phone.trim().isNotEmpty) {
      body['phone'] = phone.trim();
    }
    final json = await client.sendJson('PATCH', '/patients/$id', body: body);
    return Patient.fromJson(json);
  }

  Future<List<Doctor>> listDoctors({int offset = 0}) {
    return _list('/directory/doctors', offset, (json) => Doctor.fromJson(json));
  }

  Future<List<Patient>> listAllPatients() => _collect(listPatients);

  Future<List<Doctor>> listAllDoctors() => _collect(listDoctors);

  Future<List<T>> _collect<T>(
    Future<List<T>> Function({int offset}) load,
  ) async {
    final all = <T>[];
    while (all.length < 100) {
      final page = await load(offset: all.length);
      all.addAll(page);
      if (!hasAnotherPage(page.length)) break;
    }
    return all;
  }

  Future<List<Appointment>> listAppointments({int offset = 0}) {
    return _list('/appointments', offset, (json) => Appointment.fromJson(json));
  }

  Future<Appointment> createAppointment({
    required String patientId,
    required String doctorObjectId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    final json = await client.sendJson(
      'POST',
      '/appointments',
      body: {
        'patient_id': patientId,
        'doctor_object_id': doctorObjectId,
        'starts_at': formatApiDateTime(startsAt),
        'ends_at': formatApiDateTime(endsAt),
      },
    );
    return Appointment.fromJson(json);
  }

  Future<List<AppUser>> listUsers({int offset = 0}) {
    return _list('/admin/users', offset, (json) => AppUser.fromJson(json));
  }

  Future<AppUser> setUserActive(
    String objectId, {
    required bool isActive,
  }) async {
    final json = await client.sendJson(
      'PATCH',
      '/admin/users/$objectId',
      body: {'is_active': isActive},
    );
    return AppUser.fromJson(json);
  }

  Future<Assignment> assignDoctor({
    required String patientId,
    required String doctorObjectId,
  }) async {
    final json = await client.sendJson(
      'POST',
      '/patients/$patientId/assignments',
      body: {'doctor_object_id': doctorObjectId},
    );
    return Assignment.fromJson(json);
  }

  Future<void> unassignDoctor({
    required String patientId,
    required String doctorObjectId,
  }) async {
    await client.sendJson(
      'DELETE',
      '/patients/$patientId/assignments/$doctorObjectId',
    );
  }

  Future<List<ClinicalNote>> listNotes(String patientId, {int offset = 0}) {
    return _list(
      '/patients/$patientId/notes',
      offset,
      (json) => ClinicalNote.fromJson(json),
    );
  }

  Future<ClinicalNote?> findNote(String patientId, String noteId) async {
    var offset = 0;
    while (offset < 100) {
      final page = await listNotes(patientId, offset: offset);
      for (final note in page) {
        if (note.id == noteId) return note;
      }
      if (!hasAnotherPage(page.length)) return null;
      offset += page.length;
    }
    return null;
  }

  Future<ClinicalNote> createNote(
    String patientId, {
    required String content,
  }) async {
    final json = await client.sendJson(
      'POST',
      '/patients/$patientId/notes',
      body: {'content': content.trim()},
    );
    return ClinicalNote.fromJson(json);
  }

  Future<List<NoteCorrection>> listCorrections(
    String patientId,
    String noteId, {
    int offset = 0,
  }) {
    return _list(
      '/patients/$patientId/notes/$noteId/corrections',
      offset,
      (json) => NoteCorrection.fromJson(json),
    );
  }

  Future<NoteCorrection> createCorrection(
    String patientId,
    String noteId, {
    required String content,
    required String reason,
    required int expectedRevision,
  }) async {
    final json = await client.sendJson(
      'POST',
      '/patients/$patientId/notes/$noteId/corrections',
      body: {
        'content': content.trim(),
        'reason': reason.trim(),
        'expected_revision': expectedRevision,
      },
    );
    return NoteCorrection.fromJson(json);
  }

  Future<List<AuditEvent>> listAuditEvents({int offset = 0}) {
    return _list('/audit/events', offset, (json) => AuditEvent.fromJson(json));
  }

  Future<Appointment> cancelAppointment(String id) async {
    final json = await client.sendJson('POST', '/appointments/$id/cancel');
    return Appointment.fromJson(json);
  }

  Future<List<T>> _list<T>(
    String path,
    int offset,
    T Function(Map<String, dynamic>) decode,
  ) async {
    final rows = await client.getList(
      path,
      query: {'limit': '$clinicPageSize', 'offset': '$offset'},
    );
    return [
      for (final row in rows)
        if (row is Map<String, dynamic>)
          decode(row)
        else if (row is Map)
          decode(Map<String, dynamic>.from(row)),
    ];
  }
}
