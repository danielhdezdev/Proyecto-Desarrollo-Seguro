import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/entra.dart';

class ApiFieldError {
  const ApiFieldError({required this.field, required this.message});

  final String field;
  final String message;
}

class ApiException implements Exception {
  const ApiException(
    this.statusCode, {
    required this.message,
    this.retryAfter,
    this.fields = const [],
  });

  final int statusCode;
  final String message;
  final Duration? retryAfter;
  final List<ApiFieldError> fields;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isUnavailable => statusCode == 503;

  @override
  String toString() => message;
}

/// Cliente HTTP. El token es el access token de esta API, nunca el ID token.
class ApiClient {
  ApiClient({
    http.Client? client,
    Uri? baseUri,
    this.readAccessToken,
    this.renewAccessToken,
  }) : _client = client ?? http.Client(),
       baseUri = baseUri ?? EntraConfig.apiBaseUri;

  final http.Client _client;
  final Uri baseUri;
  Future<String?> Function()? readAccessToken;
  Future<bool> Function()? renewAccessToken;
  bool _renewing = false;

  Future<String> healthMessage() async {
    final body = await getJson('/');
    final message = body['message'];
    if (message is String) return message;
    throw const ApiException(200, message: 'Respuesta inesperada');
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
  }) async {
    final response = await _send('GET', path, query: query);
    return _object(response);
  }

  Future<List<Object?>> getList(
    String path, {
    Map<String, String>? query,
  }) async {
    final response = await _send('GET', path, query: query);
    if (response.body.isEmpty) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is List) return decoded;
    throw ApiException(response.statusCode, message: 'Respuesta inesperada');
  }

  Future<Map<String, dynamic>> sendJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final response = await _send(method, path, body: body);
    if (response.body.isEmpty) return const {};
    return _object(response);
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool retried = false,
  }) async {
    final token = readAccessToken == null ? null : await readAccessToken!();
    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) headers['Content-Type'] = 'application/json';
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    final streamed = await _client.send(
      http.Request(method, baseUri.replace(path: path, queryParameters: query))
        ..headers.addAll(headers)
        ..body = body == null ? '' : jsonEncode(body),
    );
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode == 401 &&
        !retried &&
        !_renewing &&
        renewAccessToken != null) {
      _renewing = true;
      try {
        final renewed = await renewAccessToken!();
        if (renewed) {
          return await _send(
            method,
            path,
            query: query,
            body: body,
            retried: true,
          );
        }
      } finally {
        _renewing = false;
      }
    }
    if (response.statusCode >= 400) {
      throw _exception(response);
    }
    return response;
  }

  Map<String, dynamic> _object(http.Response response) {
    if (response.body.isEmpty) return const {};
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw ApiException(response.statusCode, message: 'Respuesta inesperada');
  }

  ApiException _exception(http.Response response) {
    final retryHeader = response.headers['retry-after'];
    final seconds = retryHeader == null ? null : int.tryParse(retryHeader);
    final retryAfter = seconds == null ? null : Duration(seconds: seconds);
    Object? detail;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) detail = decoded['detail'];
    } catch (_) {
      detail = null;
    }
    final fields = <ApiFieldError>[];
    final message = switch (response.statusCode) {
      401 => 'La sesión venció. Vuelve a entrar.',
      403 => 'No tienes permiso para esta operación.',
      404 => 'No se encontró el registro.',
      409 =>
        detail is String
            ? detail
            : 'El registro cambió. Vuelve a leerlo antes de enviar.',
      422 => _validationMessage(detail, fields),
      429 =>
        retryAfter == null
            ? 'Demasiadas solicitudes.'
            : 'Espera ${retryAfter.inSeconds} segundos.',
      503 => 'El servicio no está disponible. No se reintentó el envío.',
      _ => 'La API respondió ${response.statusCode}.',
    };
    return ApiException(
      response.statusCode,
      message: message,
      retryAfter: retryAfter,
      fields: fields,
    );
  }

  String _validationMessage(Object? detail, List<ApiFieldError> fields) {
    if (detail is List) {
      for (final item in detail) {
        if (item is! Map) continue;
        final loc = item['loc'];
        final field = loc is List && loc.isNotEmpty
            ? loc.last.toString()
            : 'formulario';
        final text = item['msg'];
        fields.add(
          ApiFieldError(
            field: field,
            message: text is String ? text : 'Dato no válido',
          ),
        );
      }
    }
    if (fields.isEmpty) return 'Revisa los datos del formulario.';
    return fields.map((field) => '${field.field}: ${field.message}').join('\n');
  }

  void close() => _client.close();
}
