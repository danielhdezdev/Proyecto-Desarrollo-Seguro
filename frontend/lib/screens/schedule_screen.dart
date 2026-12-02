import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/api_time.dart';
import '../api/clinic_api.dart';
import '../models/clinic_records.dart';

class DoctorScheduleScreen extends StatefulWidget {
  const DoctorScheduleScreen({super.key, required this.clinic});

  final ClinicApi clinic;

  @override
  State<DoctorScheduleScreen> createState() => _DoctorScheduleScreenState();
}

class _DoctorScheduleScreenState extends State<DoctorScheduleScreen> {
  final _appointments = <Appointment>[];
  var _patients = <Patient>[];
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
          widget.clinic.listAppointments(),
          widget.clinic.listAllPatients(),
        ]);
        if (!mounted) return;
        setState(() {
          _appointments
            ..clear()
            ..addAll(results[0] as List<Appointment>);
          _patients = results[1] as List<Patient>;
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
      setState(() {
        _error = error.message;
        if (error.isForbidden) _hasMore = false;
      });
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Agenda')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
                  child: Text('Estas citas no abren el expediente.'),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!),
                  ),
                if (_appointments.isEmpty && _error == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No hay citas en esta página.'),
                  ),
                for (final appointment in _appointments)
                  ListTile(
                    title: Text(_patientName(appointment.patientId)),
                    subtitle: Text(
                      '${formatLocalDateTime(appointment.startsAt)} – '
                      '${formatLocalDateTime(appointment.endsAt)}'
                      '${appointment.isScheduled ? '' : ' · cancelada'}',
                    ),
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
