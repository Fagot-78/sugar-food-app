import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  final String _baseUrl;
  final String _token;
  final http.Client _client;

  ApiService({
    required String baseUrl,
    required String token,
    http.Client? client,
  })  : _baseUrl = baseUrl,
        _token = token,
        _client = client ?? http.Client();

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $_token',
      };

  Future<bool> healthCheck() async {
    try {
      final response = await _client
          .get(Uri.parse('$_baseUrl/health'))
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> pushSyncData({
    required List<Map<String, dynamic>> sugarRecords,
    required List<Map<String, dynamic>> foodEntries,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$_baseUrl/api/sync/push'),
          headers: _headers,
          body: jsonEncode({
            'sugar_records': sugarRecords,
            'food_entries': foodEntries,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Sync push failed: ${response.statusCode}');
  }

  Future<Map<String, dynamic>> pullSyncData({
    required DateTime since,
  }) async {
    final response = await _client
        .get(
          Uri.parse(
            '$_baseUrl/api/sync/pull?since=${Uri.encodeComponent(since.toIso8601String())}',
          ),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Sync pull failed: ${response.statusCode}');
  }

  void dispose() {
    _client.close();
  }
}
