import 'dart:convert';

import 'package:clinica_web/api/api_client.dart';
import 'package:clinica_web/api/clinic_api.dart';
import 'package:clinica_web/app.dart';
import 'package:clinica_web/auth/session_controller.dart';
import 'package:clinica_web/models/clinic_records.dart';
import 'package:clinica_web/models/current_user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('la corrección envía la revisión esperada y no repite un 409', () async {
    final requests = <http.Request>[];
    final client = ApiClient(
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') {
          return http.Response('[]', 200);
        }
        return http.Response(
          jsonEncode({
            'id': 'corr-1',
            'note_id': 'note-1',
            'revision_number': 1,
            'author_object_id': 'medico-1',
            'content': 'Texto corregido',
            'reason': 'Aclaración',
            'created_at': '2026-01-02T00:00:00Z',
          }),
          201,
        );
      }),
    );

    await ClinicApi(client).createCorrection(
      'patient-1',
      'note-1',
      content: ' Texto corregido ',
      reason: ' Aclaración ',
      expectedRevision: 0,
    );

    expect(jsonDecode(requests.single.body), {
      'content': 'Texto corregido',
      'reason': 'Aclaración',
      'expected_revision': 0,
    });
    expect(
      requests.single.url.path,
      '/patients/patient-1/notes/note-1/corrections',
    );
  });

  testWidgets('el médico lee la nota como texto y reintenta tras releer', (
    tester,
  ) async {
    final clinic = _FakeClinic();
    final session = SessionController(
      initialUser: const CurrentUser(
        objectId: 'medico-1',
        tenantId: 'tenant',
        roles: ['medico'],
      ),
      clinic: clinic,
    );
    await tester.pumpWidget(ClinicaApp(session: session));
    await tester.pump();

    expect(find.text('Pacientes'), findsNothing);
    await tester.tap(find.text('Expedientes asignados'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana López'));
    await tester.pumpAndSettle();

    expect(find.text('<b>vigente</b>'), findsOneWidget);

    await tester.tap(find.text('<b>vigente</b>'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextField).at(1));
    await tester.enterText(find.byType(TextField).at(0), 'Texto corregido');
    await tester.enterText(find.byType(TextField).at(1), 'Aclaración');
    final correct = find.widgetWithText(FilledButton, 'Corregir');
    await tester.ensureVisible(correct);
    await tester.tap(correct);
    await tester.pumpAndSettle();

    expect(
      find.text('La nota cambió; consulta su revisión vigente'),
      findsOneWidget,
    );
    expect(clinic.revisions, [0]);

    await tester.ensureVisible(correct);
    await tester.tap(correct);
    await tester.pumpAndSettle();

    expect(clinic.revisions, [0, 1]);
  });

  testWidgets('la agenda no abre el expediente', (tester) async {
    final session = SessionController(
      initialUser: const CurrentUser(
        objectId: 'medico-1',
        tenantId: 'tenant',
        roles: ['medico'],
      ),
      clinic: _FakeClinic(),
    );
    await tester.pumpWidget(ClinicaApp(session: session));
    await tester.pump();

    await tester.tap(find.text('Agenda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana López'));
    await tester.pumpAndSettle();

    expect(find.text('Agenda'), findsWidgets);
    expect(find.text('<b>vigente</b>'), findsNothing);
    expect(find.text('Cancelar'), findsNothing);
    expect(find.text('Nueva'), findsNothing);
  });
}

class _FakeClinic extends ClinicApi {
  _FakeClinic()
    : super(
        ApiClient(client: MockClient((_) async => http.Response('[]', 200))),
      );

  final revisions = <int>[];

  @override
  Future<List<Patient>> listPatients({int offset = 0}) async {
    return const [
      Patient(
        id: 'patient-1',
        firstName: 'Ana',
        lastName: 'López',
        birthDate: '1990-01-02',
      ),
    ];
  }

  @override
  Future<List<ClinicalNote>> listNotes(
    String patientId, {
    int offset = 0,
  }) async {
    return [
      ClinicalNote(
        id: 'note-1',
        patientId: patientId,
        authorObjectId: 'medico-1',
        content: 'Original',
        effectiveContent: '<b>vigente</b>',
        revisionNumber: revisions.isEmpty ? 0 : 1,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    ];
  }

  @override
  Future<ClinicalNote?> findNote(String patientId, String noteId) async {
    final notes = await listNotes(patientId);
    return notes.single;
  }

  @override
  Future<List<NoteCorrection>> listCorrections(
    String patientId,
    String noteId, {
    int offset = 0,
  }) async {
    return const [];
  }

  @override
  Future<NoteCorrection> createCorrection(
    String patientId,
    String noteId, {
    required String content,
    required String reason,
    required int expectedRevision,
  }) async {
    revisions.add(expectedRevision);
    if (revisions.length == 1) {
      throw const ApiException(
        409,
        message: 'La nota cambió; consulta su revisión vigente',
      );
    }
    return NoteCorrection(
      id: 'corr-1',
      noteId: noteId,
      revisionNumber: expectedRevision + 1,
      authorObjectId: 'medico-1',
      content: content,
      reason: reason,
      createdAt: DateTime.utc(2026, 1, 2),
    );
  }

  @override
  Future<List<Appointment>> listAppointments({int offset = 0}) async {
    return [
      Appointment(
        id: 'appt-1',
        patientId: 'patient-1',
        doctorObjectId: 'medico-1',
        startsAt: DateTime(2026, 12, 10, 10),
        endsAt: DateTime(2026, 12, 10, 10, 30),
        status: 'scheduled',
      ),
    ];
  }
}
