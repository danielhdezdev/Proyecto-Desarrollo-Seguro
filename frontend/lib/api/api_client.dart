import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/entra.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, {this.message});

  final int statusCode;
  final String? message;

  @override
  String toString() => message ?? 'La API respondió $statusCode';
}

/// Cliente HTTP sin sesión. El login OIDC entra en una rama posterior.
class ApiClient {
  ApiClient({http.Client? client, Uri? baseUri})
    : _client = client ?? http.Client(),
      baseUri = baseUri ?? EntraConfig.apiBaseUri;

  final http.Client _client;
  final Uri baseUri;

  Future<String> healthMessage() async {
    final response = await _client.get(baseUri);
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode);
    }
    final body = jsonDecode(response.body);
    if (body is Map && body['message'] is String) {
      return body['message'] as String;
    }
    throw ApiException(response.statusCode, message: 'Respuesta inesperada');
  }

  void close() => _client.close();
}
