import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/api_time.dart';
import '../api/clinic_api.dart';
import '../models/clinic_records.dart';
import '../widgets/clinic_chrome.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({
    super.key,
    required this.clinic,
    required this.currentObjectId,
  });

  final ClinicApi clinic;
  final String currentObjectId;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _users = <AppUser>[];
  var _loading = true;
  var _loadingMore = false;
  var _hasMore = false;
  String? _pendingId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final page = await widget.clinic.listUsers(
        offset: reset ? 0 : _users.length,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _users
            ..clear()
            ..addAll(page);
        } else {
          _users.addAll(page);
        }
        _hasMore = hasAnotherPage(page.length);
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        if (error.isForbidden) _hasMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudieron cargar los usuarios.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _setActive(AppUser user, {required bool isActive}) async {
    if (user.objectId == widget.currentObjectId || _pendingId != null) return;
    setState(() {
      _pendingId = user.objectId;
      _error = null;
    });
    try {
      final updated = await widget.clinic.setUserActive(
        user.objectId,
        isActive: isActive,
      );
      if (!mounted) return;
      setState(() {
        final index = _users.indexWhere(
          (item) => item.objectId == user.objectId,
        );
        if (index >= 0) _users[index] = updated;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo cambiar el estado de la cuenta.');
    } finally {
      if (mounted) setState(() => _pendingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Usuarios')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ClinicFrame(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                children: [
                  const ClinicBanner(
                    message:
                        'Desactivar una cuenta invalida sus tokens actuales. '
                        'Para volver a entrar hace falta un inicio de sesión nuevo. '
                        'Tu propia cuenta no se puede cambiar aquí.',
                  ),
                  if (_error != null)
                    ClinicBanner(message: _error!, tone: ClinicTone.error),
                  if (_users.isEmpty && _error == null)
                    const ClinicEmpty(
                      message: 'No hay usuarios en esta página.',
                      icon: Icons.badge_outlined,
                    ),
                  for (final user in _users)
                    ClinicTile(
                      leading: InitialsAvatar(name: user.label),
                      title: Text(user.label),
                      subtitle: Text(
                        [
                          user.objectId,
                          if (user.isDoctor) 'Médico',
                          if (user.lastSeenAt != null)
                            'Visto ${formatLocalDateTime(user.lastSeenAt!)}',
                        ].join('\n'),
                      ),
                      trailing: user.objectId == widget.currentObjectId
                          ? const StatusPill('Tu cuenta')
                          : TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: user.isActive
                                    ? Theme.of(context).colorScheme.error
                                    : Theme.of(context).colorScheme.primary,
                              ),
                              onPressed: _pendingId == null
                                  ? () => _setActive(
                                      user,
                                      isActive: !user.isActive,
                                    )
                                  : null,
                              child: Text(
                                _pendingId == user.objectId
                                    ? 'Guardando…'
                                    : user.isActive
                                    ? 'Desactivar'
                                    : 'Activar',
                              ),
                            ),
                    ),
                  if (_hasMore)
                    LoadMoreButton(
                      loading: _loadingMore,
                      onPressed: () => _load(reset: false),
                    ),
                ],
              ),
            ),
    );
  }
}
