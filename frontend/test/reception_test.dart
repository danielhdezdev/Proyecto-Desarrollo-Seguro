import 'dart:convert';

import 'package:clinica_web/api/api_client.dart';
import 'package:clinica_web/api/api_time.dart';
import 'package:clinica_web/api/clinic_api.dart';
import 'package:clinica_web/app.dart';
import 'package:clinica_web/auth/session_controller.dart';
import 'package:clinica_web/models/clinic_records.dart';
import 'package:clinica_web/models/current_user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('la cita se envía con zona y segundos enteros', () {
    final formatted = formatApiDateTime(DateTime(2026, 12, 10, 10, 0, 30));

    expect(formatted, matches(RegExp(r'^2026-12-10T10:00:30[+-]\d{2}:\d{2}$')));
    expect(formatted.contains('.'), isFalse);
  });

  test(
    'el alta de paciente omite el teléfono vacío y pagina el listado',
    () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode([
                {
                  'id': 'p1',
                  'first_name': 'Ana',
                  'last_name': 'López',
                  'birth_date': '1990-01-02',
                  'phone': null,
                  'created_at': '2026-01-01T00:00:00Z',
                },
              ]),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'id': 'p2',
              'first_name': 'Luis',
              'last_name': 'Paz',
              'birth_date': '1991-02-03',
              'phone': null,
              'created_at': '2026-01-01T00:00:00Z',
            }),
            201,
          );
        }),
      );
      final clinic = ClinicApi(client);

      final page = await clinic.listPatients(offset: 20);
      final created = await clinic.createPatient(
        firstName: ' Luis ',
        lastName: ' Paz ',
        birthDate: '1991-02-03',
        phone: '   ',
      );

      expect(page.single.fullName, 'Ana López');
      expect(requests.first.url.queryParameters, {
        'limit': '20',
        'offset': '20',
      });
      expect(created.firstName, 'Luis');
      expect(jsonDecode(requests.last.body), {
        'first_name': 'Luis',
        'last_name': 'Paz',
        'birth_date': '1991-02-03',
      });
    },
  );

  testWidgets('recepción abre el listado de pacientes', (tester) async {
    final session = SessionController(
      initialUser: const CurrentUser(
        objectId: 'recepcion',
        tenantId: 'tenant',
        roles: ['recepcion'],
      ),
      clinic: _FakeClinic(),
    );
    await tester.pumpWidget(ClinicaApp(session: session));
    await tester.pump();

    await tester.tap(find.text('Pacientes'));
    await tester.pumpAndSettle();

    expect(find.text('Ana López'), findsOneWidget);
    expect(find.text('Notas'), findsNothing);
  });
}

class _FakeClinic extends ClinicApi {
  _FakeClinic()
    : super(
        ApiClient(client: MockClient((_) async => http.Response('[]', 200))),
      );

  @override
  Future<List<Patient>> listPatients({int offset = 0}) async {
    return const [
      Patient(
        id: 'p1',
        firstName: 'Ana',
        lastName: 'López',
        birthDate: '1990-01-02',
      ),
    ];
  }
}
