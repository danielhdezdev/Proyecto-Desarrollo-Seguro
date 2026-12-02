import 'package:clinica_web/api/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('un 401 renueva el token una vez y repite la lectura', () async {
    var calls = 0;
    var renewals = 0;
    final client = ApiClient(
      client: MockClient((request) async {
        calls += 1;
        if (calls == 1) {
          return http.Response('{"detail":"vencido"}', 401);
        }
        return http.Response(
          '{"object_id":"a","tenant_id":"b","roles":["medico"]}',
          200,
        );
      }),
      readAccessToken: () async => 'token-viejo',
      renewAccessToken: () async {
        renewals += 1;
        return true;
      },
    );

    final body = await client.getJson('/auth/me');

    expect(body['roles'], ['medico']);
    expect(calls, 2);
    expect(renewals, 1);
  });

  test('un segundo 401 no se reintenta otra vez', () async {
    var calls = 0;
    final client = ApiClient(
      client: MockClient((request) async {
        calls += 1;
        return http.Response('{"detail":"vencido"}', 401);
      }),
      renewAccessToken: () async => true,
    );

    await expectLater(
      () => client.getJson('/auth/me'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'La sesión venció. Vuelve a entrar.',
        ),
      ),
    );
    expect(calls, 2);
  });

  test('403, 404, 422 y 429 se explican sin el cuerpo completo', () async {
    final forbidden = ApiClient(
      client: MockClient(
        (_) async => http.Response('{"detail":"nota secreta"}', 403),
      ),
    );
    await expectLater(
      () => forbidden.getJson('/patients/x/notes'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'No tienes permiso para esta operación.',
        ),
      ),
    );

    final missing = ApiClient(
      client: MockClient((_) async => http.Response('{}', 404)),
    );
    await expectLater(
      () => missing.getJson('/patients/x'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'No se encontró el registro.',
        ),
      ),
    );

    final invalid = ApiClient(
      client: MockClient(
        (_) async => http.Response(
          '{"detail":[{"loc":["body","phone"],"type":"value_error","msg":"formato"}]}',
          422,
        ),
      ),
    );
    await expectLater(
      () => invalid.sendJson('POST', '/patients', body: const {}),
      throwsA(
        isA<ApiException>().having(
          (error) => error.fields.single.field,
          'field',
          'phone',
        ),
      ),
    );

    final limited = ApiClient(
      client: MockClient(
        (_) async => http.Response(
          '{"detail":"lento"}',
          429,
          headers: {'retry-after': '12'},
        ),
      ),
    );
    await expectLater(
      () => limited.getJson('/patients'),
      throwsA(
        isA<ApiException>()
            .having(
              (error) => error.retryAfter,
              'retryAfter',
              const Duration(seconds: 12),
            )
            .having((error) => error.message, 'message', 'Espera 12 segundos.'),
      ),
    );
  });

  test('un POST con 503 no se reintenta', () async {
    var calls = 0;
    final client = ApiClient(
      client: MockClient((_) async {
        calls += 1;
        return http.Response('{"detail":"pausa"}', 503);
      }),
    );

    await expectLater(
      () => client.sendJson(
        'POST',
        '/patients',
        body: const {'first_name': 'Ana'},
      ),
      throwsA(
        isA<ApiException>().having(
          (error) => error.isUnavailable,
          'unavailable',
          isTrue,
        ),
      ),
    );
    expect(calls, 1);
  });
}
