import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/api_time.dart';
import '../api/clinic_api.dart';
import '../models/clinic_records.dart';
import '../widgets/clinic_chrome.dart';
import '../widgets/section_card.dart';

class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key, required this.clinic});

  final ClinicApi clinic;

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  final _appointments = <Appointment>[];
  var _patients = <Patient>[];
  var _doctors = <Doctor>[];
  var _loading = true;
  var _loadingMore = false;
  var _hasMore = false;
  String? _error;
  String? _cancellingId;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    setState(() {
      if (reset) {
        _loading = true;
      } else {
        _loadingMore = true;
      }
      _error = null;
    });
    try {
      if (reset) {
        final results = await Future.wait([
          widget.clinic.listAllPatients(),
          widget.clinic.listAllDoctors(),
          widget.clinic.listAppointments(),
        ]);
        if (!mounted) return;
        setState(() {
          _patients = results[0] as List<Patient>;
          _doctors = results[1] as List<Doctor>;
          _appointments
            ..clear()
            ..addAll(results[2] as List<Appointment>);
          _hasMore = hasAnotherPage(_appointments.length);
        });
      } else {
        final page = await widget.clinic.listAppointments(
          offset: _appointments.length,
        );
        if (!mounted) return;
        setState(() {
          _appointments.addAll(page);
          _hasMore = hasAnotherPage(page.length);
        });
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo cargar la agenda.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  String _patientName(String id) {
    for (final patient in _patients) {
      if (patient.id == id) return patient.fullName;
    }
    return id;
  }

  String _doctorName(String id) {
    for (final doctor in _doctors) {
      if (doctor.objectId == id) return doctor.label;
    }
    return id;
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AppointmentFormScreen(
          clinic: widget.clinic,
          patients: _patients,
          doctors: _doctors,
        ),
      ),
    );
    if (saved == true) _load(reset: true);
  }

  Future<void> _cancel(Appointment appointment) async {
    setState(() => _cancellingId = appointment.id);
    try {
      await widget.clinic.cancelAppointment(appointment.id);
      if (!mounted) return;
      await _load(reset: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _cancellingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Citas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _create,
        label: const Text('Nueva'),
        icon: const Icon(Icons.event),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ClinicFrame(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 96),
                children: [
                  if (_error != null)
                    ClinicBanner(message: _error!, tone: ClinicTone.error),
                  if (_appointments.isEmpty && _error == null)
                    const ClinicEmpty(
                      message: 'No hay citas en esta página.',
                      icon: Icons.event_busy_outlined,
                    ),
                  for (final appointment in _appointments)
                    ClinicTile(
                      leading: InitialsAvatar(
                        name: _patientName(appointment.patientId),
                      ),
                      title: Text(_patientName(appointment.patientId)),
                      subtitle: Text(
                        '${_doctorName(appointment.doctorObjectId)}\n'
                        '${formatLocalDateTime(appointment.startsAt)} – '
                        '${formatLocalDateTime(appointment.endsAt)}',
                      ),
                      trailing: appointment.isScheduled
                          ? TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: Theme.of(context)
                                    .colorScheme
                                    .error,
                              ),
                              onPressed: _cancellingId == null
                                  ? () => _cancel(appointment)
                                  : null,
                              child: Text(
                                _cancellingId == appointment.id
                                    ? 'Cancelando…'
                                    : 'Cancelar',
                              ),
                            )
                          : const StatusPill(
                              'Cancelada',
                              tone: ClinicTone.error,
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

class AppointmentFormScreen extends StatefulWidget {
  const AppointmentFormScreen({
    super.key,
    required this.clinic,
    required this.patients,
    required this.doctors,
  });

  final ClinicApi clinic;
  final List<Patient> patients;
  final List<Doctor> doctors;

  @override
  State<AppointmentFormScreen> createState() => _AppointmentFormScreenState();
}

class _AppointmentFormScreenState extends State<AppointmentFormScreen> {
  String? _patientId;
  String? _doctorId;
  final _date = TextEditingController();
  final _start = TextEditingController();
  final _end = TextEditingController();
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _date.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final starts = combineLocalDateAndTime(_date.text, _start.text);
    final ends = combineLocalDateAndTime(_date.text, _end.text);
    if (_patientId == null ||
        _doctorId == null ||
        starts == null ||
        ends == null) {
      setState(
        () =>
            _error = 'Elige paciente, médico y un horario AAAA-MM-DD y HH:MM.',
      );
      return;
    }
    if (!ends.isAfter(starts)) {
      setState(
        () => _error = 'La hora de fin tiene que ser posterior al inicio.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.clinic.createAppointment(
        patientId: _patientId!,
        doctorObjectId: _doctorId!,
        startsAt: starts,
        endsAt: ends,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo reservar la cita.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva cita')),
      body: ClinicFrame(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
          children: [
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Reservar horario',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Paciente, médico y un intervalo del mismo día.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  ClinicField(
                    child: DropdownButtonFormField<String>(
                      initialValue: _patientId,
                      decoration: const InputDecoration(labelText: 'Paciente'),
                      items: [
                        for (final patient in widget.patients)
                          DropdownMenuItem(
                            value: patient.id,
                            child: Text(patient.fullName),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _patientId = value),
                    ),
                  ),
                  ClinicField(
                    child: DropdownButtonFormField<String>(
                      initialValue: _doctorId,
                      decoration: const InputDecoration(labelText: 'Médico'),
                      items: [
                        for (final doctor in widget.doctors)
                          DropdownMenuItem(
                            value: doctor.objectId,
                            child: Text(doctor.label),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _doctorId = value),
                    ),
                  ),
                  ClinicField(
                    child: TextField(
                      controller: _date,
                      decoration: const InputDecoration(
                        labelText: 'Fecha',
                        hintText: 'AAAA-MM-DD',
                      ),
                    ),
                  ),
                  ClinicField(
                    child: TextField(
                      controller: _start,
                      decoration: const InputDecoration(
                        labelText: 'Inicio',
                        hintText: 'HH:MM',
                      ),
                    ),
                  ),
                  ClinicField(
                    child: TextField(
                      controller: _end,
                      decoration: const InputDecoration(
                        labelText: 'Fin',
                        hintText: 'HH:MM',
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Reservando…' : 'Reservar'),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    ClinicBanner(message: _error!, tone: ClinicTone.error),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
