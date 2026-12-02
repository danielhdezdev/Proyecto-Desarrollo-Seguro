import 'package:flutter/material.dart';

import 'auth/session_controller.dart';
import 'screens/session_screens.dart';

class ClinicaApp extends StatefulWidget {
  const ClinicaApp({super.key, required this.session});

  final SessionController session;

  @override
  State<ClinicaApp> createState() => _ClinicaAppState();
}

class _ClinicaAppState extends State<ClinicaApp> {
  @override
  void initState() {
    super.initState();
    widget.session.addListener(_rebuild);
    widget.session.start();
  }

  @override
  void dispose() {
    widget.session.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return MaterialApp(
      title: 'Expedientes clínicos',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F6E6E)),
        useMaterial3: true,
      ),
      home: !session.ready
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : session.user == null
          ? LoginScreen(session: session)
          : RoleShell(key: ValueKey(session.user!.objectId), session: session),
    );
  }
}
