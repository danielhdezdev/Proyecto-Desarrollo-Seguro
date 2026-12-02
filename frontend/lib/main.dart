import 'package:flutter/material.dart';

import 'api/clinic_api.dart';
import 'app.dart';
import 'auth/entra_session.dart';
import 'auth/session_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final entra = EntraSession();
  runApp(
    ClinicaApp(
      session: SessionController(
        startAction: entra.restore,
        signInAction: entra.signIn,
        signOutAction: entra.signOut,
        clinic: ClinicApi(entra.api),
      ),
    ),
  );
}
