import 'package:flutter/material.dart';

import '../auth/session_controller.dart';
import '../models/current_user.dart';
import '../theme/clinic_theme.dart';
import '../widgets/clinic_chrome.dart';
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
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: ClinicColors.pineDeep,
      body: Stack(
        children: [
          const Positioned(
            top: -140,
            right: -90,
            child: _Wash(size: 340, alpha: 0.07),
          ),
          const Positioned(
            bottom: -160,
            left: -100,
            child: _Wash(size: 380, alpha: 0.05),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 42,
                        offset: const Offset(0, 18),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const ClinicMark(),
                        const SizedBox(height: 18),
                        Text(
                          'Expedientes clínicos',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Registro de la consulta',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 22),
                        const Divider(),
                        const SizedBox(height: 18),
                        Text(
                          'Entrar',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Usa la cuenta del rol que quieres probar. '
                          'La cuenta .dev se queda en la terminal.',
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: session.busy ? null : session.signIn,
                            child: Text(session.busy ? 'Entrando…' : 'Entrar'),
                          ),
                        ),
                        if (session.error != null) ...[
                          const SizedBox(height: 16),
                          ClinicBanner(
                            message: session.error!,
                            tone: ClinicTone.error,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Wash extends StatelessWidget {
  const _Wash({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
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
    final visible = roleSections
        .where((section) => user.hasRole(section.role))
        .toList();
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Text('Expedientes clínicos'),
        actions: [
          Center(child: StatusPill(user.roleLabel)),
          TextButton(onPressed: session.signOut, child: const Text('Salir')),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 960;
          return ClinicFrame(
            maxWidth: 1040,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
              children: [
                Text(
                  'CONSULTA',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                    letterSpacing: 1.6,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  visible.length == 1
                      ? 'Un área disponible'
                      : 'Áreas de trabajo',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Elige un área. Cada rol solo ve lo suyo.',
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                _AreaGrid(
                  wide: wide,
                  children: [
                    for (final section in visible)
                      _AreaCard(
                        section: section,
                        onTap: _openSection(context, section),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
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

class _AreaGrid extends StatelessWidget {
  const _AreaGrid({required this.wide, required this.children});

  final bool wide;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!wide) {
      return Column(
        children: [
          for (final child in children) ...[child, const SizedBox(height: 12)],
        ],
      );
    }
    final rows = <Widget>[];
    for (var index = 0; index < children.length; index += 2) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: children[index]),
                const SizedBox(width: 12),
                Expanded(
                  child: index + 1 < children.length
                      ? children[index + 1]
                      : const SizedBox(),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _AreaCard extends StatelessWidget {
  const _AreaCard({required this.section, required this.onTap});

  final RoleSection section;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              IconBadge(icon: _iconFor(section.id), tone: ClinicTone.success),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      section.detail,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String id) {
    return switch (id) {
      'patients' => Icons.personal_injury_outlined,
      'appointments' => Icons.calendar_month_outlined,
      'records' => Icons.folder_shared_outlined,
      'schedule' => Icons.event_available_outlined,
      'assignments' => Icons.link_outlined,
      'users' => Icons.badge_outlined,
      'audit' => Icons.fact_check_outlined,
      _ => Icons.chevron_right,
    };
  }
}
