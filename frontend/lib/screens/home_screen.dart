import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../config/entra.dart';
import '../widgets/section_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.apiClient});

  final ApiClient? apiClient;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final ApiClient _api = widget.apiClient ?? ApiClient();
  String? _apiStatus;
  bool _checking = false;

  @override
  void dispose() {
    if (widget.apiClient == null) {
      _api.close();
    }
    super.dispose();
  }

  Future<void> _checkApi() async {
    setState(() {
      _checking = true;
      _apiStatus = null;
    });
    try {
      final message = await _api.healthMessage();
      if (!mounted) return;
      setState(() => _apiStatus = message);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _apiStatus = error.toString());
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _apiStatus = 'No hay respuesta en ${EntraConfig.apiBaseUri}',
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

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
                  'Flutter Web',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                const Text(
                  'La aplicación está en http://localhost:3000. '
                  'El inicio de sesión llega en el siguiente cambio.',
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _checking ? null : _checkApi,
                  child: Text(_checking ? 'Comprobando…' : 'Comprobar API'),
                ),
                if (_apiStatus != null) ...[
                  const SizedBox(height: 16),
                  Text(_apiStatus!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
