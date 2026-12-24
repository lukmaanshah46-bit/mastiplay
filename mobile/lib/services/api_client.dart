import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiClient {
  static const String permanentCloudServerUrl = 'https://mastiplay-backend-production-dbc12986.up.railway.app/api';
  static const String defaultPublicServerUrl = permanentCloudServerUrl;
  static const List<String> fallbackUrls = [
    permanentCloudServerUrl,
    'http://127.0.0.1:4000/api',
    'http://10.0.2.2:4000/api',
  ];
  String baseUrl;

  ApiClient({String? initialBaseUrl})
      : baseUrl = initialBaseUrl ??
            (kIsWeb ? 'http://127.0.0.1:4000/api' : defaultPublicServerUrl);

  String get socketOrigin => baseUrl.replaceFirst(RegExp(r'/api/?$'), '');

  Future<Map<String, dynamic>> getJson(String path, {Duration timeout = const Duration(seconds: 20)}) async {
    final res = await http
        .get(Uri.parse('$baseUrl$path'))
        .timeout(timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 28),
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl$path'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(timeout);
    return _decode(res);
  }

  Future<Map<String, dynamic>> putJson(String path, Map<String, dynamic> body) async {
    final res = await http
        .put(
          Uri.parse('$baseUrl$path'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    return _decode(res);
  }

  Future<Map<String, dynamic>> deleteJson(String path) async {
    final res = await http
        .delete(Uri.parse('$baseUrl$path'))
        .timeout(const Duration(seconds: 15));
    return _decode(res);
  }

  Map<String, dynamic> _decode(http.Response res) {
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw Exception(decoded['error'] ?? 'HTTP ${res.statusCode}');
    }
    return decoded;
  }
}
