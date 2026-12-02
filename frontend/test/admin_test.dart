import 'dart:convert';

import 'package:clinica_web/api/api_client.dart';
import 'package:clinica_web/api/clinic_api.dart';
import 'package:clinica_web/app.dart';
import 'package:clinica_web/auth/session_controller.dart';
import 'package:clinica_web/models/clinic_records.dart';
import 'package:clinica_web/models/current_user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('el admin pagina usuarios y cambia el estado de otra cuenta', () async {
    final requests = <http.Request>[];
    final client = ApiClient(
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode([
              {
                'object_id': 'other-user',
                'display_name': 'Médico de prueba',
                'is_active': true,
                'is_doctor': true,
                'tokens_valid_after': '2026-01-01T00:00:00Z',
                'last_seen_at': '2026-01-02T00:00:00Z',
              },
            ]),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'object_id': 'other-user',
            'display_name': 'Médico de prueba',
            'is_active': false,
            'is_doctor': true,
            'tokens_valid_after': '2026-01-03T00:00:00Z',
            'last_seen_at': '2026-01-02T00:00:00Z',
          }),
          200,
        );
      }),
    );
    final clinic = ClinicApi(client);

    final page = await clinic.listUsers(offset: 20);
    final updated = await clinic.setUserActive('other-user', isActive: false);

    expect(page.single.label, 'Médico de prueba');
    expect(requests.first.url.queryParameters, {'limit': '20', 'offset': '20'});
    expect(updated.isActive, isFalse);
    expect(jsonDecode(requests.last.body), {'is_active': false});
    expect(requests.last.url.path, '/admin/users/other-user');
  });

  test(
    'asignar envía solo el médico y retirar usa la ruta de la relación',
    () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          if (request.method == 'DELETE') {
            return http.Response(
              jsonEncode({'message': 'Asignación retirada'}),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'patient_id': 'patient-1',
              'doctor_object_id': 'doctor-1',
              'assigned_by_object_id': 'admin-1',
              'assigned_at': '2026-01-01T00:00:00Z',
            }),
            201,
          );
        }),
      );
      final clinic = ClinicApi(client);

      final created = await clinic.assignDoctor(
        patientId: 'patient-1',
        doctorObjectId: 'doctor-1',
      );
      await clinic.unassignDoctor(
        patientId: 'patient-1',
        doctorObjectId: 'doctor-1',
      );

      expect(created.doctorObjectId, 'doctor-1');
      expect(jsonDecode(requests.first.body), {'doctor_object_id': 'doctor-1'});
      expect(requests.last.method, 'DELETE');
      expect(
        requests.last.url.path,
        '/patients/patient-1/assignments/doctor-1',
      );
    },
  );

  testWidgets('administración abre usuarios y no toca su propia cuenta', (
    tester,
  ) async {
    final session = SessionController(
      initialUser: const CurrentUser(
        objectId: 'admin-1',
        tenantId: 'tenant',
        roles: ['admin_app'],
      ),
      clinic: _FakeClinic(),
    );
    await tester.pumpWidget(ClinicaApp(session: session));
    await tester.pump();

    expect(find.text('Pacientes'), findsNothing);
    expect(find.text('Notas'), findsNothing);

    await tester.tap(find.text('Usuarios'));
    await tester.pumpAndSettle();

    expect(find.text('Tu cuenta'), findsOneWidget);
    expect(find.text('Desactivar'), findsOneWidget);
    expect(find.text('Médico de prueba'), findsOneWidget);
  });
}

class _FakeClinic extends ClinicApi {
  _FakeClinic()
    : super(
        ApiClient(client: MockClient((_) async => http.Response('[]', 200))),
      );

  @override
  Future<List<AppUser>> listUsers({int offset = 0}) async {
    return const [
      AppUser(
        objectId: 'admin-1',
        displayName: 'Admin local',
        isActive: true,
        isDoctor: false,
      ),
      AppUser(
        objectId: 'doctor-1',
        displayName: 'Médico de prueba',
        isActive: true,
        isDoctor: true,
      ),
    ];
  }
}
