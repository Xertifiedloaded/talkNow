
import 'dart:convert';

import 'package:shelf/shelf.dart';

dynamic normalizeJson(dynamic value) {
  if (value is DateTime) {
    return value.toUtc().toIso8601String();
  }

  if (value is Map) {
    return value.map(
      (key, item) => MapEntry(
        key.toString(),
        normalizeJson(item),
      ),
    );
  }

  if (value is Iterable) {
    return value.map(normalizeJson).toList();
  }

  return value;
}

Response jsonResponse(
  Object? data, {
  int status = 200,
  Map<String, Object>? headers,
}) {
  return Response(
    status,
    body: jsonEncode(normalizeJson(data)),
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'access-control-allow-origin': '*',
      'access-control-allow-headers':
          'Origin, Content-Type, Accept, Authorization',
      'access-control-allow-methods':
          'GET, POST, PUT, PATCH, DELETE, OPTIONS',
      ...?headers,
    },
  );
}

Future<Map<String, dynamic>> bodyJson(Request request) async {
  final raw = await request.readAsString();
  final body = raw.trim();

  if (body.isEmpty) {
    return <String, dynamic>{};
  }

  final contentType = request.headers['content-type']
          ?.split(';')
          .first
          .trim()
          .toLowerCase() ??
      '';

  if (contentType == 'application/x-www-form-urlencoded') {
    return Uri.splitQueryString(body).map(
      (key, value) => MapEntry(key, value as dynamic),
    );
  }

  if (contentType.isNotEmpty &&
      contentType != 'application/json' &&
      !contentType.endsWith('+json')) {
    throw const FormatException(
      'Unsupported request format. Send JSON data.',
    );
  }

  final cleanedBody = body.startsWith('\uFEFF')
      ? body.substring(1)
      : body;

  dynamic decoded;

  try {
    decoded = jsonDecode(cleanedBody);
  } on FormatException {
    throw const FormatException(
      'Invalid JSON request body. Check the request data and try again.',
    );
  }

  if (decoded is! Map) {
    throw const FormatException(
      'A JSON object is required.',
    );
  }

  return Map<String, dynamic>.from(decoded);
}
