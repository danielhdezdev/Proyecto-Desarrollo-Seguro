import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/api_time.dart';
import '../api/clinic_api.dart';
import '../models/clinic_records.dart';
import '../widgets/clinic_chrome.dart';
import '../widgets/section_card.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({
    super.key,
    required this.clinic,
    required this.patient,
    required this.currentObjectId,
  });

  final ClinicApi clinic;
  final Patient patient;
  final String currentObjectId;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _notes = <ClinicalNote>[];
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
      final page = await widget.clinic.listNotes(
        widget.patient.id,
        offset: reset ? 0 : _notes.length,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _notes
            ..clear()
            ..addAll(page);
        } else {
          _notes.addAll(page);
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
      setState(() => _error = 'No se pudieron cargar las notas.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            NoteFormScreen(clinic: widget.clinic, patientId: widget.patient.id),
      ),
    );
    if (saved == true) _load(reset: true);
  }

  Future<void> _open(ClinicalNote note) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NoteDetailScreen(
          clinic: widget.clinic,
          patientId: widget.patient.id,
          note: note,
          currentObjectId: widget.currentObjectId,
        ),
      ),
    );
    if (changed == true) _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.patient.fullName)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _create,
        label: const Text('Nota'),
        icon: const Icon(Icons.note_add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ClinicFrame(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 96),
                children: [
                  const ClinicBanner(
                    message: 'El texto se muestra tal cual, sin formato.',
                  ),
                  if (_error != null)
                    ClinicBanner(message: _error!, tone: ClinicTone.error),
                  if (_notes.isEmpty && _error == null)
                    const ClinicEmpty(
                      message: 'Este expediente no tiene notas.',
                      icon: Icons.notes_outlined,
                    ),
                  for (final note in _notes)
                    ClinicTile(
                      leading: const IconBadge(
                        icon: Icons.sticky_note_2_outlined,
                      ),
                      title: Text(
                        note.effectiveContent,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        'Revisión ${note.revisionNumber} · '
                        '${formatLocalDateTime(note.createdAt)}',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      onTap: () => _open(note),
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

class NoteFormScreen extends StatefulWidget {
  const NoteFormScreen({
    super.key,
    required this.clinic,
    required this.patientId,
  });

  final ClinicApi clinic;
  final String patientId;

  @override
  State<NoteFormScreen> createState() => _NoteFormScreenState();
}

class _NoteFormScreenState extends State<NoteFormScreen> {
  final _content = TextEditingController();
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final content = _content.text.trim();
    if (content.isEmpty) {
      setState(() => _error = 'Escribe el texto de la nota.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.clinic.createNote(widget.patientId, content: content);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo guardar la nota.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva nota')),
      body: ClinicFrame(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
          children: [
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Texto de la nota',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Se guarda tal cual, sin formato.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _content,
                    maxLength: 4000,
                    minLines: 6,
                    maxLines: 12,
                    decoration: const InputDecoration(
                      labelText: 'Texto',
                      alignLabelWithHint: true,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    ClinicBanner(message: _error!, tone: ClinicTone.error),
                  ],
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Guardando…' : 'Guardar'),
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

class NoteDetailScreen extends StatefulWidget {
  const NoteDetailScreen({
    super.key,
    required this.clinic,
    required this.patientId,
    required this.note,
    required this.currentObjectId,
  });

  final ClinicApi clinic;
  final String patientId;
  final ClinicalNote note;
  final String currentObjectId;

  @override
  State<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends State<NoteDetailScreen> {
  final _content = TextEditingController();
  final _reason = TextEditingController();
  final _corrections = <NoteCorrection>[];
  late ClinicalNote _note;
  late int _revision;
  var _loading = true;
  var _loadingMore = false;
  var _hasMore = false;
  var _saving = false;
  var _stale = false;
  var _changed = false;
  String? _error;

  bool get _isAuthor =>
      _note.authorObjectId.toLowerCase() ==
      widget.currentObjectId.toLowerCase();

  @override
  void initState() {
    super.initState();
    _note = widget.note;
    _revision = widget.note.revisionNumber;
    _load(reset: true);
  }

  @override
  void dispose() {
    _content.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset, bool clearError = true}) async {
    if (reset) {
      setState(() {
        _loading = true;
        if (clearError) _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final page = await widget.clinic.listCorrections(
        widget.patientId,
        _note.id,
        offset: reset ? 0 : _corrections.length,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _corrections
            ..clear()
            ..addAll(page);
        } else {
          _corrections.addAll(page);
        }
        _hasMore = hasAnotherPage(page.length);
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        if (error.isForbidden) _hasMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo cargar el historial.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _reread() async {
    setState(() {
      _saving = true;
      _stale = true;
    });
    try {
      final fresh = await widget.clinic.findNote(widget.patientId, _note.id);
      if (!mounted) return;
      if (fresh == null) {
        setState(() => _error = 'No se encontró el registro.');
        return;
      }
      setState(() {
        _note = fresh;
        _revision = fresh.revisionNumber;
        _stale = false;
        _changed = true;
      });
      await _load(reset: true, clearError: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        if (error.isForbidden) _stale = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo volver a leer la nota.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _correct() async {
    if (_stale || _saving) return;
    final content = _content.text.trim();
    final reason = _reason.text.trim();
    if (content.isEmpty || reason.isEmpty) {
      setState(() => _error = 'La corrección necesita texto y motivo.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.clinic.createCorrection(
        widget.patientId,
        _note.id,
        content: content,
        reason: reason,
        expectedRevision: _revision,
      );
      if (!mounted) return;
      _content.clear();
      _reason.clear();
      _changed = true;
      await _reread();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
      if (error.statusCode == 409) await _reread();
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo guardar la corrección.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Nota')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ClinicFrame(
                maxWidth: 760,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
                  children: [
                    SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusPill('Revisión $_revision'),
                          const SizedBox(height: 12),
                          Text(
                            'Texto vigente',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(_note.effectiveContent),
                          if (_note.content != _note.effectiveContent) ...[
                            const SizedBox(height: 18),
                            Text(
                              'Original',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _note.content,
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_isAuthor)
                      SectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Corregir',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Si la nota cambió, se vuelve a leer antes de '
                              'permitir otro envío.',
                            ),
                            const SizedBox(height: 14),
                            ClinicField(
                              child: TextField(
                                controller: _content,
                                maxLength: 4000,
                                minLines: 3,
                                maxLines: 6,
                                decoration: const InputDecoration(
                                  labelText: 'Texto nuevo',
                                  alignLabelWithHint: true,
                                ),
                              ),
                            ),
                            ClinicField(
                              child: TextField(
                                controller: _reason,
                                maxLength: 500,
                                decoration: const InputDecoration(
                                  labelText: 'Motivo',
                                ),
                              ),
                            ),
                            if (_error != null) ...[
                              ClinicBanner(
                                message: _error!,
                                tone: ClinicTone.error,
                              ),
                            ],
                            const SizedBox(height: 4),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _saving
                                    ? null
                                    : (_stale ? _reread : _correct),
                                child: Text(
                                  _saving
                                      ? 'Guardando…'
                                      : _stale
                                      ? 'Volver a leer'
                                      : 'Corregir',
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      const ClinicBanner(
                        message:
                            'Solo el autor original puede corregir esta nota.',
                      ),
                    if (_error != null && !_isAuthor)
                      ClinicBanner(message: _error!, tone: ClinicTone.error),
                    if (_corrections.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Historial',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                    ],
                    for (final correction in _corrections)
                      ClinicTile(
                        leading: const IconBadge(icon: Icons.history_rounded),
                        title: Text(correction.content),
                        subtitle: Text(
                          'Revisión ${correction.revisionNumber}\n'
                          '${correction.reason}\n'
                          '${formatLocalDateTime(correction.createdAt)}',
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
      ),
    );
  }
}
