import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/api_time.dart';
import '../api/clinic_api.dart';
import '../models/clinic_records.dart';

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key, required this.clinic});

  final ClinicApi clinic;

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  final _events = <AuditEvent>[];
  var _loading = true;
  var _loadingMore = false;
  var _hasMore = false;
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
      final page = await widget.clinic.listAuditEvents(
        offset: reset ? 0 : _events.length,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _events
            ..clear()
            ..addAll(page);
        } else {
          _events.addAll(page);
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
      setState(() => _error = 'No se pudieron cargar los eventos.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  String _resource(AuditEvent event) {
    final id = event.resourceId;
    if (id == null || id.isEmpty) return event.resourceType;
    return '${event.resourceType} · $id';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Auditoría')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
                  child: Text(
                    'Solo metadatos de acceso. El texto de las notas no se muestra.',
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!),
                  ),
                if (_events.isEmpty && _error == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No hay eventos en esta página.'),
                  ),
                for (final event in _events)
                  ListTile(
                    title: Text('${event.action} · ${event.outcomeLabel}'),
                    subtitle: Text(
                      '${event.actorLabel}\n'
                      '${_resource(event)}'
                      '${event.relatedObjectId == null ? '' : '\nRelacionado ${event.relatedObjectId}'}'
                      '\n${formatLocalDateTime(event.createdAt)}',
                    ),
                    isThreeLine: true,
                  ),
                if (_hasMore)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: OutlinedButton(
                      onPressed: _loadingMore
                          ? null
                          : () => _load(reset: false),
                      child: Text(_loadingMore ? 'Cargando…' : 'Cargar más'),
                    ),
                  ),
              ],
            ),
    );
  }
}
