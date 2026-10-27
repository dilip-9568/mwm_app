import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/app_config.dart';
import '../storage/secure_storage.dart';

class ApiClient {
  final http.Client _client = http.Client();

  Map<String, String> _getHeaders() {
    final token = SecureStorage.getSessionToken();
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }

    return headers;
  }

  Future<Map<String, dynamic>> get(String endpoint) async {
    final url = Uri.parse('${AppConfig.apiBaseUrl}$endpoint');
    try {
      final response = await _client.get(url, headers: _getHeaders()).timeout(
        const Duration(seconds: 30),
      );
      return _handleResponse(response);
    } catch (e) {
      throw ApiException('Failed to fetch $endpoint: $e');
    }
  }

  Future<Map<String, dynamic>> post(String endpoint, Map<String, dynamic> body) async {
    final url = Uri.parse('${AppConfig.apiBaseUrl}$endpoint');
    try {
      final response = await _client.post(
        url,
        headers: _getHeaders(),
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 30));
      return _handleResponse(response);
    } catch (e) {
      throw ApiException('Failed to post to $endpoint: $e');
    }
  }

  Map<String, dynamic> _handleResponse(http.Response response) {
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else if (response.statusCode == 401) {
      throw UnauthorizedException('Unauthorized');
    } else if (response.statusCode == 403) {
      throw ForbiddenException('Forbidden');
    } else if (response.statusCode == 404) {
      throw NotFoundException('Not found');
    } else if (response.statusCode >= 500) {
      throw ServerException('Server error: ${response.statusCode}');
    } else {
      throw ApiException('Error: ${response.statusCode} - ${response.body}');
    }
  }
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}

class UnauthorizedException implements ApiException {
  @override
  final String message;
  UnauthorizedException(this.message);

  @override
  String toString() => message;
}

class ForbiddenException implements ApiException {
  @override
  final String message;
  ForbiddenException(this.message);

  @override
  String toString() => message;
}

class NotFoundException implements ApiException {
  @override
  final String message;
  NotFoundException(this.message);

  @override
  String toString() => message;
}

class ServerException implements ApiException {
  @override
  final String message;
  ServerException(this.message);

  @override
  String toString() => message;
}
