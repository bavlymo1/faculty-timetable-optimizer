import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiClient {
  // Empty baseUrl resolves to same-origin relative paths in production builds.
  static const String _defaultUrl = bool.hasEnvironment('API_BASE_URL')
      ? String.fromEnvironment('API_BASE_URL')
      : (kReleaseMode ? '' : 'http://localhost:8000');

  final String baseUrl;
  final http.Client? _httpClient;

  ApiClient({String? baseUrl, this._httpClient})
    : baseUrl = (baseUrl ?? _defaultUrl).trim().replaceAll(RegExp(r'/+$'), '');

  Future<bool> checkHealth() async {
    try {
      final uri = Uri.parse(
        baseUrl.isEmpty ? '/api/health' : '$baseUrl/api/health',
      );
      final future = _httpClient != null ? _httpClient.get(uri) : http.get(uri);
      final response = await future.timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return false;
      final body = jsonDecode(response.body);
      return body is Map<String, dynamic> && body['status'] == 'ok';
    } on Exception {
      return false;
    }
  }
}
