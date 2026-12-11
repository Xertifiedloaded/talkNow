import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';

Response jsonResponse(Object? data,
        {int status = 200, Map<String, String> headers = const {}}) =>
    Response(status, body: jsonEncode(data), headers: {
      'content-type': 'application/json; charset=utf-8',
      ...headers
    });
Future<Map<String, dynamic>> bodyJson(Request request) async {
  final raw = await request.readAsString();
  if (raw.isEmpty) return {};
  final value = jsonDecode(raw);
  if (value is! Map) throw FormatException('A JSON object is required');
  return Map<String, dynamic>.from(value);
}

String? stringValue(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;
String? bearer(Request request) {
  final h = request.headers['authorization'];
  if (h != null && h.toLowerCase().startsWith('bearer ')) {
    return h.substring(7).trim();
  }
  return request.cookies
          .firstWhere((c) => c.name == 'whatnow_session',
              orElse: () => Cookie('x', ''))
          .value
          .isEmpty
      ? null
      : request.cookies.firstWhere((c) => c.name == 'whatnow_session').value;
}

extension on Request {
  get cookies => null;
}
