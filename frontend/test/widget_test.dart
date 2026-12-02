import 'package:flutter_test/flutter_test.dart';

import 'package:clinica_web/app.dart';

void main() {
  testWidgets('la pantalla inicial muestra el puerto de Flutter', (
    tester,
  ) async {
    await tester.pumpWidget(const ClinicaApp());

    expect(find.text('Expedientes clínicos'), findsOneWidget);
    expect(find.textContaining('http://localhost:3000'), findsOneWidget);
    expect(find.text('Comprobar API'), findsOneWidget);
  });
}
