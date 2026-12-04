import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../features/optimization/models/optimization_models.dart';
import '../../features/problem_setup/models/problem_models.dart';

class ApiException implements Exception {
  const ApiException({
    this.statusCode,
    required this.code,
    required this.message,
    this.issues = const <ValidationIssue>[],
    this.isNetworkError = false,
  });

  final int? statusCode;
  final String code;
  final String message;
  final List<ValidationIssue> issues;
  final bool isNetworkError;

  @override
  String toString() =>
      'ApiException($code, status=$statusCode, network=$isNetworkError): $message';
}

class ApiClient {
  // Empty baseUrl resolves to same-origin relative paths in production builds.
  static const String _defaultUrl = bool.hasEnvironment('API_BASE_URL')
      ? String.fromEnvironment('API_BASE_URL')
      : (kReleaseMode ? '' : 'http://localhost:8000');

  static const Map<String, String> _jsonHeaders = <String, String>{
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  final String baseUrl;
  final http.Client? _httpClient;
  final Duration timeout;

  ApiClient({
    String? baseUrl,
    this._httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : baseUrl = (baseUrl ?? _defaultUrl).trim().replaceAll(RegExp(r'/+$'), '');

  Uri _buildUri(String path, [Map<String, String>? queryParameters]) {
    if (baseUrl.isEmpty) {
      return Uri(
        path: path,
        queryParameters: queryParameters == null || queryParameters.isEmpty
            ? null
            : queryParameters,
      );
    }
    final uri = Uri.parse('$baseUrl$path');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    return uri.replace(queryParameters: queryParameters);
  }

  Future<http.Response> _send(
    Future<http.Response> Function(http.Client client) request, {
    Duration? requestTimeout,
  }) async {
    final ownsClient = _httpClient == null;
    final client = _httpClient ?? http.Client();
    try {
      return await request(client).timeout(requestTimeout ?? timeout);
    } on TimeoutException catch (e) {
      throw ApiException(
        code: 'timeout',
        message: 'Request timed out: ${e.message ?? 'no response'}',
        isNetworkError: true,
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        code: 'network_error',
        message: e.message,
        isNetworkError: true,
      );
    } on Exception catch (e) {
      throw ApiException(
        code: 'network_error',
        message: e.toString(),
        isNetworkError: true,
      );
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  Future<T> _requestJson<T>({
    required Future<http.Response> Function(http.Client client) request,
    required Set<int> expectedStatuses,
    required T Function(Object? json) parser,
  }) async {
    final response = await _send(request);
    if (!expectedStatuses.contains(response.statusCode)) {
      throw _parseErrorResponse(response);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException catch (e) {
      throw ApiException(
        statusCode: response.statusCode,
        code: 'invalid_response',
        message: 'Invalid JSON response from server: ${e.message}',
      );
    }

    try {
      return parser(decoded);
    } on FormatException catch (e) {
      throw ApiException(
        statusCode: response.statusCode,
        code: 'invalid_response',
        message: 'Unexpected response payload: ${e.message}',
      );
    }
  }

  ApiException _parseErrorResponse(http.Response response) {
    final status = response.statusCode;
    final fallbackCode = _defaultErrorCode(status);
    final rawBody = response.body.trim();

    if (rawBody.isEmpty) {
      return ApiException(
        statusCode: status,
        code: fallbackCode,
        message: 'Request failed with HTTP $status.',
      );
    }

    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is Map<String, dynamic>) {
        if (decoded.containsKey('code') &&
            decoded.containsKey('message') &&
            decoded.containsKey('issues')) {
          final detail = ApiErrorDetail.fromJson(decoded);
          return ApiException(
            statusCode: status,
            code: detail.code,
            message: detail.message,
            issues: detail.issues,
          );
        }

        if (decoded.containsKey('detail')) {
          return _parseFastApiDetail(status, fallbackCode, decoded['detail']);
        }
      }
    } on FormatException {
      // Fall through to plain text error message below.
    }

    return ApiException(
      statusCode: status,
      code: fallbackCode,
      message: rawBody,
    );
  }

  ApiException _parseFastApiDetail(
    int status,
    String fallbackCode,
    Object? detail,
  ) {
    if (detail is String && detail.isNotEmpty) {
      return ApiException(
        statusCode: status,
        code: fallbackCode,
        message: detail,
      );
    }

    if (detail is Map<String, dynamic>) {
      final code = detail['code'] is String
          ? detail['code'] as String
          : fallbackCode;
      final message = detail['message'] is String
          ? detail['message'] as String
          : jsonEncode(detail);
      return ApiException(statusCode: status, code: code, message: message);
    }

    if (detail is List) {
      final issues = <ValidationIssue>[];
      for (final item in detail) {
        if (item is Map) {
          final loc = item['loc'];
          final path = loc is List
              ? loc.map((part) => part.toString()).join('.')
              : '';
          final msg = item['msg']?.toString() ?? 'Validation error';
          final type = item['type']?.toString() ?? 'validation_error';
          issues.add(ValidationIssue(code: type, path: path, message: msg));
        }
      }
      final summary = issues.isNotEmpty
          ? issues.map((i) => i.message).join('; ')
          : 'Validation error';
      return ApiException(
        statusCode: status,
        code: fallbackCode,
        message: summary,
        issues: List<ValidationIssue>.unmodifiable(issues),
      );
    }

    return ApiException(
      statusCode: status,
      code: fallbackCode,
      message: 'Request failed with HTTP $status.',
    );
  }

  static String _defaultErrorCode(int statusCode) {
    return switch (statusCode) {
      404 => 'not_found',
      409 => 'conflict',
      422 => 'validation_error',
      >= 500 => 'server_error',
      _ => 'http_error',
    };
  }

  Future<bool> checkHealth() async {
    try {
      final uri = _buildUri('/api/health');
      final response = await _send(
        (client) => client.get(uri),
        requestTimeout: const Duration(seconds: 5),
      );
      if (response.statusCode != 200) return false;
      final body = jsonDecode(response.body);
      return body is Map<String, dynamic> && body['status'] == 'ok';
    } on Object {
      return false;
    }
  }

  Future<ValidationResult> validateProblem(Problem problem) {
    final uri = _buildUri('/api/validate');
    return _requestJson(
      request: (client) => client.post(
        uri,
        headers: _jsonHeaders,
        body: jsonEncode(problem.toJson()),
      ),
      expectedStatuses: const <int>{200},
      parser: (json) => ValidationResult.fromJson(json),
    );
  }

  Future<JobAccepted> startOptimization({
    required AlgorithmType algorithm,
    required Problem problem,
    required OptimizationConfig config,
  }) {
    final uri = _buildUri('/api/optimize');
    final payload = OptimizeRequest(
      algorithm: algorithm,
      problem: problem,
      config: config,
    );
    return _requestJson(
      request: (client) => client.post(
        uri,
        headers: _jsonHeaders,
        body: jsonEncode(payload.toJson()),
      ),
      expectedStatuses: const <int>{202},
      parser: (json) => JobAccepted.fromJson(json),
    );
  }

  Future<JobAccepted> startComparison({
    required Problem problem,
    required OptimizationConfig config,
  }) {
    final uri = _buildUri('/api/compare');
    final payload = CompareRequest(problem: problem, config: config);
    return _requestJson(
      request: (client) => client.post(
        uri,
        headers: _jsonHeaders,
        body: jsonEncode(payload.toJson()),
      ),
      expectedStatuses: const <int>{202},
      parser: (json) => JobAccepted.fromJson(json),
    );
  }

  Future<JobList> listJobs({int limit = 20, int offset = 0}) {
    final uri = _buildUri('/api/jobs', <String, String>{
      'limit': '$limit',
      'offset': '$offset',
    });
    return _requestJson(
      request: (client) => client.get(uri, headers: _jsonHeaders),
      expectedStatuses: const <int>{200},
      parser: (json) => JobList.fromJson(json),
    );
  }

  Future<Job> getJob(String jobId) {
    final encodedId = Uri.encodeComponent(jobId);
    final uri = _buildUri('/api/jobs/$encodedId');
    return _requestJson(
      request: (client) => client.get(uri, headers: _jsonHeaders),
      expectedStatuses: const <int>{200},
      parser: (json) => Job.fromJson(json),
    );
  }

  Future<CancelResponse> cancelJob(String jobId) {
    final encodedId = Uri.encodeComponent(jobId);
    final uri = _buildUri('/api/jobs/$encodedId/cancel');
    return _requestJson(
      request: (client) => client.post(uri, headers: _jsonHeaders),
      expectedStatuses: const <int>{200, 202},
      parser: (json) => CancelResponse.fromJson(json),
    );
  }
}
