
import 'package:shelf/shelf.dart';

import '../config/database.dart';
import '../utils/auth.dart';
import '../utils/http.dart';

Middleware authMiddleware({bool adminOnly = false}) =>
    (Handler inner) => (Request request) async {
      final token = bearer(request);

      if (token == null) {
        return jsonResponse(
          {'message': 'Authentication required'},
          status: 401,
        );
      }

      final payload = Auth.decode(token);

      if (payload == null || payload['sub'] == null) {
        return jsonResponse(
          {'message': 'Session expired or invalid'},
          status: 401,
        );
      }

      final user = await Database.users.findOne({
        '_id': payload['sub'],
      });

      if (user == null || user['status'] == 'suspended') {
        return jsonResponse(
          {'message': 'Account unavailable'},
          status: 401,
        );
      }

      if (adminOnly && user['role'] != 'admin') {
        return jsonResponse(
          {'message': 'Administrator access required'},
          status: 403,
        );
      }

      return inner(
        request.change(
          context: {'user': user},
        ),
      );
    };
