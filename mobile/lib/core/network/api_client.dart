import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../../data/services/secure_storage_service.dart';
import 'api_exceptions.dart';

/// Centralized HTTP client managing API communication, JWT auth headers, and response parsing.
class ApiClient {
  final http.Client _httpClient;
  final SecureStorageService _storageService;
  final String _baseUrl;

  ApiClient({
    http.Client? httpClient,
    SecureStorageService? storageService,
    String? baseUrl,
  })  : _httpClient = httpClient ?? http.Client(),
        _storageService = storageService ?? SecureStorageService(),
        _baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  /// Builds request URI with base URL and optional query parameters.
  Uri _buildUri(String path, [Map<String, dynamic>? queryParams]) {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final fullUrl = '$_baseUrl$cleanPath';

    if (queryParams == null || queryParams.isEmpty) {
      return Uri.parse(fullUrl);
    }

    // Convert values to strings and discard nulls
    final Map<String, String> stringParams = {};
    queryParams.forEach((key, value) {
      if (value != null && value.toString().isNotEmpty) {
        stringParams[key] = value.toString();
      }
    });

    return Uri.parse(fullUrl).replace(queryParameters: stringParams);
  }

  /// Generates HTTP headers, automatically injecting Authorization Bearer token when required.
  Future<Map<String, String>> _headers({bool requiresAuth = true}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (requiresAuth) {
      final token = await _storageService.getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }

    return headers;
  }

  /// Sends a GET request.
  Future<dynamic> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = true,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final headers = await _headers(requiresAuth: requiresAuth);

      final response = await _httpClient
          .get(uri, headers: headers)
          .timeout(AppConfig.receiveTimeout);

      return _handleResponse(response);
    } on SocketException catch (e) {
      throw NetworkException('Unable to reach server. Please check your connection.', details: e.message);
    } on TimeoutException {
      throw NetworkException('Request timed out. Please try again.');
    } on FormatException catch (e) {
      throw ApiException('Malformed response received from server: ${e.message}');
    }
  }

  /// Sends a POST request.
  Future<dynamic> post(
    String endpoint, {
    dynamic body,
    bool requiresAuth = true,
  }) async {
    try {
      final uri = _buildUri(endpoint);
      final headers = await _headers(requiresAuth: requiresAuth);

      final response = await _httpClient
          .post(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          )
          .timeout(AppConfig.receiveTimeout);

      return _handleResponse(response);
    } on SocketException catch (e) {
      throw NetworkException('Unable to reach server. Please check your connection.', details: e.message);
    } on TimeoutException {
      throw NetworkException('Request timed out. Please try again.');
    } on FormatException catch (e) {
      throw ApiException('Malformed response received from server: ${e.message}');
    }
  }

  /// Sends a PUT request.
  Future<dynamic> put(
    String endpoint, {
    dynamic body,
    bool requiresAuth = true,
  }) async {
    try {
      final uri = _buildUri(endpoint);
      final headers = await _headers(requiresAuth: requiresAuth);

      final response = await _httpClient
          .put(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          )
          .timeout(AppConfig.receiveTimeout);

      return _handleResponse(response);
    } on SocketException catch (e) {
      throw NetworkException('Unable to reach server. Please check your connection.', details: e.message);
    } on TimeoutException {
      throw NetworkException('Request timed out. Please try again.');
    } on FormatException catch (e) {
      throw ApiException('Malformed response received from server: ${e.message}');
    }
  }

  /// Sends a DELETE request.
  Future<dynamic> delete(
    String endpoint, {
    bool requiresAuth = true,
  }) async {
    try {
      final uri = _buildUri(endpoint);
      final headers = await _headers(requiresAuth: requiresAuth);

      final response = await _httpClient
          .delete(uri, headers: headers)
          .timeout(AppConfig.receiveTimeout);

      return _handleResponse(response);
    } on SocketException catch (e) {
      throw NetworkException('Unable to reach server. Please check your connection.', details: e.message);
    } on TimeoutException {
      throw NetworkException('Request timed out. Please try again.');
    } on FormatException catch (e) {
      throw ApiException('Malformed response received from server: ${e.message}');
    }
  }

  /// Processes and parses HTTP response status codes.
  dynamic _handleResponse(http.Response response) {
    final statusCode = response.statusCode;
    final dynamic responseBody =
        response.body.isNotEmpty ? jsonDecode(utf8.decode(response.bodyBytes)) : null;

    if (statusCode >= 200 && statusCode < 300) {
      return responseBody;
    }

    // Extract error message from FastAPI ErrorResponse or detail
    String errorMessage = 'Request failed ($statusCode)';
    dynamic errorDetails;

    if (responseBody is Map<String, dynamic>) {
      if (responseBody.containsKey('error') && responseBody['error'] is Map) {
        final err = responseBody['error'];
        errorMessage = err['message'] ?? errorMessage;
        errorDetails = err['details'];
      } else if (responseBody.containsKey('detail')) {
        final detail = responseBody['detail'];
        if (detail is String) {
          errorMessage = detail;
        } else if (detail is Map<String, dynamic>) {
          final nestedError = detail['error'];
          if (nestedError is Map<String, dynamic>) {
            errorMessage = nestedError['message']?.toString() ?? errorMessage;
            errorDetails = nestedError['details'];
          } else if (detail['message'] != null) {
            errorMessage = detail['message'].toString();
            errorDetails = detail['details'];
          }
        } else if (detail is List && detail.isNotEmpty) {
          errorMessage = detail.map((d) => d['msg'] ?? d.toString()).join(', ');
          errorDetails = detail;
        }
      }
    }

    switch (statusCode) {
      case 401:
        throw UnauthorizedException(message: errorMessage);
      case 403:
        throw ForbiddenException(message: errorMessage);
      case 404:
        throw NotFoundException(message: errorMessage);
      case 422:
        throw ValidationException(errorMessage, details: errorDetails);
      case 500:
      case 502:
      case 503:
        throw ServerException(message: errorMessage);
      default:
        throw ApiException(errorMessage, statusCode: statusCode, details: errorDetails);
    }
  }
}
