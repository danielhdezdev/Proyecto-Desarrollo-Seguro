import 'package:flutter/material.dart';

import '../auth/session_controller.dart';
import '../models/current_user.dart';
import '../widgets/section_card.dart';
import 'appointments_screen.dart';
import 'audit_screen.dart';
import 'assignments_screen.dart';
import 'patients_screen.dart';
import 'records_screen.dart';
import 'schedule_screen.dart';
import 'users_screen.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expedientes clínicos')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SectionCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Entrar',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Usa la cuenta del rol que quieres probar. '
                  'La cuenta .dev se queda en la terminal.',
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: session.busy ? null : session.signIn,
                  child: Text(session.busy ? 'Entrando…' : 'Entrar'),
                ),
                if (session.error != null) ...[
                  const SizedBox(height: 16),
                  Text(session.error!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RoleShell extends StatelessWidget {
  const RoleShell({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final user = session.user!;
    final visible = roleSections.where((section) => user.hasRole(section.role));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expedientes clínicos'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(user.roleLabel),
            ),
          ),
          TextButton(onPressed: session.signOut, child: const Text('Salir')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          for (final section in visible)
            SectionCard(
              onTap: _openSection(context, section),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(section.detail),
                ],
              ),
            ),
        ],
      ),
    );
  }

  VoidCallback? _openSection(BuildContext context, RoleSection section) {
    final clinic = session.clinic;
    final user = session.user;
    if (clinic == null || user == null) return null;
    final Widget? page = switch (section.id) {
      'patients' when user.hasRole('recepcion') => PatientsScreen(
        clinic: clinic,
      ),
      'appointments' when user.hasRole('recepcion') => AppointmentsScreen(
        clinic: clinic,
      ),
      'users' when user.hasRole('admin_app') => UsersScreen(
        clinic: clinic,
        currentObjectId: user.objectId,
      ),
      'assignments' when user.hasRole('admin_app') => AssignmentsScreen(
        clinic: clinic,
      ),
      'records' when user.hasRole('medico') => AssignedRecordsScreen(
        clinic: clinic,
        currentObjectId: user.objectId,
      ),
      'schedule' when user.hasRole('medico') => DoctorScheduleScreen(
        clinic: clinic,
      ),
      'audit' when user.hasRole('auditor') => AuditScreen(clinic: clinic),
      _ => null,
    };
    if (page == null) return null;
    return () {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    };
  }
}
