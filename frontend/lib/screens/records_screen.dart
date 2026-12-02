import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/clinic_api.dart';
import '../models/clinic_records.dart';
import 'notes_screen.dart';

class AssignedRecordsScreen extends StatefulWidget {
  const AssignedRecordsScreen({
    super.key,
    required this.clinic,
    required this.currentObjectId,
  });

  final ClinicApi clinic;
  final String currentObjectId;

  @override
  State<AssignedRecordsScreen> createState() => _AssignedRecordsScreenState();
}

class _AssignedRecordsScreenState extends State<AssignedRecordsScreen> {
  final _patients = <Patient>[];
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
      final page = await widget.clinic.listPatients(
        offset: reset ? 0 : _patients.length,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _patients
            ..clear()
            ..addAll(page);
        } else {
          _patients.addAll(page);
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
      setState(() => _error = 'No se pudieron cargar los expedientes.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _open(Patient patient) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => NotesScreen(
          clinic: widget.clinic,
          patient: patient,
          currentObjectId: widget.currentObjectId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expedientes asignados')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
                  child: Text(
                    'Solo aparecen los pacientes que te asignaron. '
                    'Las notas se muestran como texto.',
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!),
                  ),
                if (_patients.isEmpty && _error == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No tienes pacientes asignados.'),
                  ),
                for (final patient in _patients)
                  ListTile(
                    title: Text(patient.fullName),
                    subtitle: Text(patient.birthDate),
                    onTap: () => _open(patient),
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
