import 'package:clinica_web/app.dart';
import 'package:clinica_web/auth/session_controller.dart';
import 'package:clinica_web/models/current_user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sin sesión muestra entrar', (tester) async {
    await tester.pumpWidget(ClinicaApp(session: SessionController()));
    await tester.pump();

    expect(find.text('Entrar'), findsWidgets);
    expect(find.text('Auditoría'), findsNothing);
  });

  testWidgets('un médico no ve auditoría y salir limpia la vista', (
    tester,
  ) async {
    final session = SessionController(
      initialUser: const CurrentUser(
        objectId: 'medico',
        tenantId: 'tenant',
        roles: ['medico'],
      ),
    );
    await tester.pumpWidget(ClinicaApp(session: session));
    await tester.pump();

    expect(find.text('Expedientes asignados'), findsOneWidget);
    expect(find.text('Auditoría'), findsNothing);
    expect(find.text('Pacientes'), findsNothing);

    await tester.tap(find.text('Salir'));
    await tester.pump();

    expect(find.text('Expedientes asignados'), findsNothing);
    expect(find.text('Entrar'), findsWidgets);
  });
}
