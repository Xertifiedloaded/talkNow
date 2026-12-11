
import 'dart:convert';

import 'package:shelf/shelf.dart';

Response jsonResponse(
  Object? data, {
  int status = 200,
  Map<String, String> headers = const {},
}) {
  return Response(
    status,
    body: jsonEncode(
      data,
      toEncodable: (value) {
        if (value is DateTime) {
          return value.toUtc().toIso8601String();
        }

        throw UnsupportedError(
          'Cannot encode ${value.runtimeType}',
        );
      },
    ),
    headers: {
      'content-type': 'application/json; charset=utf-8',
      ...headers,
    },
  );
}

Future<Map<String, dynamic>> bodyJson(Request request) async {
  final raw = await request.readAsString();

  if (raw.isEmpty) {
    return {};
  }

  final value = jsonDecode(raw);

  if (value is! Map) {
    throw FormatException('A JSON object is required');
  }

  return Map<String, dynamic>.from(value);
}

String? stringValue(Object? value) {
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }

  return null;
}

String? bearer(Request request) {
  // Check Authorization header first.
  final authorization = request.headers['authorization'];

  if (authorization != null) {
    final parts = authorization.trim().split(RegExp(r'\s+'));

    if (parts.length == 2 &&
        parts[0].toLowerCase() == 'bearer' &&
        parts[1].isNotEmpty) {
      return parts[1];
    }
  }

  // Check session cookie.
  final cookieHeader = request.headers['cookie'];

  if (cookieHeader == null || cookieHeader.isEmpty) {
    return null;
  }

  for (final cookie in cookieHeader.split(';')) {
    final separator = cookie.indexOf('=');

    if (separator <= 0) {
      continue;
    }

    final name = cookie.substring(0, separator).trim();
    final value = cookie.substring(separator + 1).trim();

    if (name == 'whatnow_session') {
      return value.isEmpty ? null : value;
    }
  }

  return null;
}
