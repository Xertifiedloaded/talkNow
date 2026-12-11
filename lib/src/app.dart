import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'config/database.dart';
import 'config/env.dart';
import 'routes/api_routes.dart';
import 'middleware/rate_limit_middleware.dart';
import 'utils/http.dart';

Future<void> runApp() async {
  await Database.connect(Env.mongoUri);
  final router = buildRouter();
  final handler = Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(rateLimitMiddleware())
      .addMiddleware(corsHeaders(headers: {
        'access-control-allow-origin': Env.appOrigin,
        'access-control-allow-credentials': 'true',
        'access-control-allow-headers':
            'Origin, Content-Type, Accept, Authorization',
        'access-control-allow-methods': 'GET, POST, PATCH, DELETE, OPTIONS'
      }))
      .addHandler((Request req) async {
    try {
      return await router(req);
    } on FormatException catch (e) {
      return jsonResponse({'message': e.message}, status: 400);
    } on ArgumentError catch (e) {
      return jsonResponse({'message': e.message}, status: 400);
    } on StateError catch (e) {
      return jsonResponse({'message': e.message}, status: 409);
    } catch (e, st) {
      stderr.writeln('$e\n$st');
      return jsonResponse({'message': 'Internal server error'}, status: 500);
    }
  });
  final server = await io.serve(handler, InternetAddress.anyIPv4, Env.port);
  stdout.writeln('WhatNow API listening on http://localhost:${server.port}');
  ProcessSignal.sigint.watch().listen((_) async {
    await Database.close();
    exit(0);
  });
}
