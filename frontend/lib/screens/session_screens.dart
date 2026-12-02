import 'package:flutter/material.dart';

import '../auth/session_controller.dart';
import '../models/current_user.dart';
import '../widgets/section_card.dart';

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
}
