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
  test(
    'el listado de auditoría pagina y deja fuera el texto clínico',
    () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode([
              {
                'id': 7,
                'actor_object_id': null,
                'action': 'clinical_note.list',
                'resource_type': 'patient',
                'resource_id': 'patient-1',
                'outcome': 'denied',
                'created_at': '2026-01-02T00:00:00Z',
                'related_object_id': null,
                'content': 'secreto clínico',
                'reason': 'motivo secreto',
              },
            ]),
            200,
          );
        }),
      );

      final page = await ClinicApi(client).listAuditEvents(offset: 20);
      final event = page.single;

      expect(requests.single.url.path, '/audit/events');
      expect(requests.single.url.queryParameters, {
        'limit': '20',
        'offset': '20',
      });
      expect(event.actorLabel, 'Sin actor');
      expect(event.outcomeLabel, 'Denegado');
      expect(event.action, 'clinical_note.list');
    },
  );

  testWidgets('auditoría muestra el evento y no el texto de la nota', (
    tester,
  ) async {
    final session = SessionController(
      initialUser: const CurrentUser(
        objectId: 'auditor-1',
        tenantId: 'tenant',
        roles: ['auditor'],
      ),
      clinic: _FakeClinic(),
    );
    await tester.pumpWidget(ClinicaApp(session: session));
    await tester.pump();

    expect(find.text('Expedientes asignados'), findsNothing);
    await tester.tap(find.text('Metadatos de acceso. Sin contenido de notas.'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('clinical_note.list · Denegado'));
    await tester.pumpAndSettle();

    expect(find.text('clinical_note.list · Denegado'), findsOneWidget);
    expect(find.textContaining('Sin actor'), findsOneWidget);
    expect(find.text('secreto clínico'), findsNothing);
    expect(find.text('motivo secreto'), findsNothing);
    expect(find.text('Nota'), findsNothing);
  });
}

class _FakeClinic extends ClinicApi {
  _FakeClinic()
    : super(
        ApiClient(client: MockClient((_) async => http.Response('[]', 200))),
      );

  @override
  Future<List<AuditEvent>> listAuditEvents({int offset = 0}) async {
    return [
      AuditEvent(
        id: 7,
        action: 'clinical_note.list',
        resourceType: 'patient',
        resourceId: 'patient-1',
        outcome: 'denied',
        createdAt: DateTime.utc(2026, 1, 2),
      ),
    ];
  }
}
