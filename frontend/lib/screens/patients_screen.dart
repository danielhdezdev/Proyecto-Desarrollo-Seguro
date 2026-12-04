import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/clinic_api.dart';
import '../models/clinic_records.dart';
import '../widgets/clinic_chrome.dart';
import '../widgets/section_card.dart';

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key, required this.clinic});

  final ClinicApi clinic;

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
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
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudieron cargar los pacientes.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _openForm([Patient? patient]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            PatientFormScreen(clinic: widget.clinic, patient: patient),
      ),
    );
    if (saved == true) _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pacientes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        label: const Text('Nuevo'),
        icon: const Icon(Icons.person_add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ClinicFrame(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 96),
                children: [
                  if (_error != null)
                    ClinicBanner(message: _error!, tone: ClinicTone.error),
                  if (_patients.isEmpty && _error == null)
                    const ClinicEmpty(
                      message: 'No hay pacientes en esta página.',
                      icon: Icons.personal_injury_outlined,
                    ),
                  for (final patient in _patients)
                    ClinicTile(
                      leading: InitialsAvatar(name: patient.fullName),
                      title: Text(patient.fullName),
                      subtitle: Text(
                        [
                          patient.birthDate,
                          if (patient.phone != null &&
                              patient.phone!.isNotEmpty)
                            patient.phone!,
                        ].join(' · '),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      onTap: () => _openForm(patient),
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

class PatientFormScreen extends StatefulWidget {
  const PatientFormScreen({super.key, required this.clinic, this.patient});

  final ClinicApi clinic;
  final Patient? patient;

  @override
  State<PatientFormScreen> createState() => _PatientFormScreenState();
}

class _PatientFormScreenState extends State<PatientFormScreen> {
  late final TextEditingController _first = TextEditingController(
    text: widget.patient?.firstName ?? '',
  );
  late final TextEditingController _last = TextEditingController(
    text: widget.patient?.lastName ?? '',
  );
  late final TextEditingController _birth = TextEditingController(
    text: widget.patient?.birthDate ?? '',
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.patient?.phone ?? '',
  );
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _birth.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool get _editing => widget.patient != null;

  Future<void> _save() async {
    final birth = _birth.text.trim();
    final phone = _phone.text.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(birth)) {
      setState(
        () => _error = 'La fecha de nacimiento usa el formato AAAA-MM-DD.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_editing) {
        final current = widget.patient!;
        final firstName = _first.text.trim() == current.firstName
            ? null
            : _first.text;
        final lastName = _last.text.trim() == current.lastName
            ? null
            : _last.text;
        final birthDate = birth == current.birthDate ? null : birth;
        final nextPhone = phone.isEmpty || phone == (current.phone ?? '')
            ? null
            : phone;
        final clearPhone = phone.isEmpty && (current.phone ?? '').isNotEmpty;
        if (firstName == null &&
            lastName == null &&
            birthDate == null &&
            nextPhone == null &&
            !clearPhone) {
          if (!mounted) return;
          Navigator.of(context).pop(false);
          return;
        }
        await widget.clinic.updatePatient(
          current.id,
          firstName: firstName,
          lastName: lastName,
          birthDate: birthDate,
          phone: nextPhone,
          clearPhone: clearPhone,
        );
      } else {
        await widget.clinic.createPatient(
          firstName: _first.text,
          lastName: _last.text,
          birthDate: birth,
          phone: phone,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo guardar el paciente.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Editar contacto' : 'Nuevo paciente'),
      ),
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
                    _editing ? 'Datos de contacto' : 'Alta de paciente',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Nombre, nacimiento y un teléfono si lo tienes.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  ClinicField(
                    child: TextField(
                      controller: _first,
                      decoration: const InputDecoration(labelText: 'Nombre'),
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  ClinicField(
                    child: TextField(
                      controller: _last,
                      decoration: const InputDecoration(labelText: 'Apellidos'),
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  ClinicField(
                    child: TextField(
                      controller: _birth,
                      decoration: const InputDecoration(
                        labelText: 'Nacimiento',
                        hintText: 'AAAA-MM-DD',
                      ),
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  ClinicField(
                    child: TextField(
                      controller: _phone,
                      decoration: const InputDecoration(labelText: 'Teléfono'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Guardando…' : 'Guardar'),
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
