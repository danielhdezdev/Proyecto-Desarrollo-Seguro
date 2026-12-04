import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/clinic_api.dart';
import '../models/clinic_records.dart';
import '../widgets/clinic_chrome.dart';
import '../widgets/section_card.dart';

final _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

class AssignmentsScreen extends StatefulWidget {
  const AssignmentsScreen({super.key, required this.clinic});

  final ClinicApi clinic;

  @override
  State<AssignmentsScreen> createState() => _AssignmentsScreenState();
}

class _AssignmentsScreenState extends State<AssignmentsScreen> {
  final _assignPatient = TextEditingController();
  final _removePatient = TextEditingController();
  final _doctors = <Doctor>[];
  String? _assignDoctorId;
  String? _removeDoctorId;
  var _loading = true;
  var _saving = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _loadDoctors();
  }

  @override
  void dispose() {
    _assignPatient.dispose();
    _removePatient.dispose();
    super.dispose();
  }

  Future<void> _loadDoctors() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final doctors = await widget.clinic.listAllDoctors();
      if (!mounted) return;
      setState(() => _doctors.addAll(doctors));
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo cargar el directorio de médicos.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _patientId(TextEditingController controller) {
    final value = controller.text.trim();
    if (!_uuidPattern.hasMatch(value)) return null;
    return value;
  }

  Future<void> _assign() async {
    final patientId = _patientId(_assignPatient);
    if (patientId == null || _assignDoctorId == null) {
      setState(
        () => _error = 'Elige un médico y pega el identificador del paciente.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.clinic.assignDoctor(
        patientId: patientId,
        doctorObjectId: _assignDoctorId!,
      );
      if (!mounted) return;
      setState(() => _notice = 'Médico asignado.');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo crear la asignación.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    final patientId = _patientId(_removePatient);
    if (patientId == null || _removeDoctorId == null) {
      setState(
        () => _error = 'Elige un médico y pega el identificador del paciente.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.clinic.unassignDoctor(
        patientId: patientId,
        doctorObjectId: _removeDoctorId!,
      );
      if (!mounted) return;
      setState(() => _notice = 'Asignación retirada.');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo retirar la asignación.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Asignaciones')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ClinicFrame(
              maxWidth: 720,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
                children: [
                  const ClinicBanner(
                    message:
                        'Pega el identificador del paciente que te dio recepción. '
                        'Esta pantalla no abre expedientes ni notas.',
                  ),
                  if (_error != null)
                    ClinicBanner(message: _error!, tone: ClinicTone.error),
                  if (_notice != null)
                    ClinicBanner(message: _notice!, tone: ClinicTone.success),
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Asignar',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 14),
                        ClinicField(
                          child: TextField(
                            controller: _assignPatient,
                            decoration: const InputDecoration(
                              labelText: 'Paciente',
                              hintText: 'Identificador',
                            ),
                          ),
                        ),
                        ClinicField(
                          child: DropdownButtonFormField<String>(
                            initialValue: _assignDoctorId,
                            decoration: const InputDecoration(
                              labelText: 'Médico',
                            ),
                            items: [
                              for (final doctor in _doctors)
                                DropdownMenuItem(
                                  value: doctor.objectId,
                                  child: Text(doctor.label),
                                ),
                            ],
                            onChanged: _saving
                                ? null
                                : (value) =>
                                      setState(() => _assignDoctorId = value),
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _saving || _doctors.isEmpty
                                ? null
                                : _assign,
                            child: Text(_saving ? 'Guardando…' : 'Asignar'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Retirar',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 14),
                        ClinicField(
                          child: TextField(
                            controller: _removePatient,
                            decoration: const InputDecoration(
                              labelText: 'Paciente',
                              hintText: 'Identificador',
                            ),
                          ),
                        ),
                        ClinicField(
                          child: DropdownButtonFormField<String>(
                            initialValue: _removeDoctorId,
                            decoration: const InputDecoration(
                              labelText: 'Médico',
                            ),
                            items: [
                              for (final doctor in _doctors)
                                DropdownMenuItem(
                                  value: doctor.objectId,
                                  child: Text(doctor.label),
                                ),
                            ],
                            onChanged: _saving
                                ? null
                                : (value) =>
                                      setState(() => _removeDoctorId = value),
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _saving || _doctors.isEmpty
                                ? null
                                : _remove,
                            child: Text(_saving ? 'Guardando…' : 'Retirar'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
