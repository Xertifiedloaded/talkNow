import 'package:shelf/shelf.dart';
import '../utils/http.dart';

Middleware rateLimitMiddleware(
    {int maxRequests = 120, Duration window = const Duration(minutes: 1)}) {
  final hits = <String, List<DateTime>>{};
  return (Handler inner) => (Request request) async {
        final ip =
            request.headers['x-forwarded-for']?.split(',').first.trim() ??
                request.headers['x-real-ip'] ??
                'unknown';
        final now = DateTime.now();
        final recent = (hits[ip] ?? <DateTime>[])
            .where((time) => now.difference(time) < window)
            .toList();
        if (recent.length >= maxRequests) {
          return jsonResponse(
              {'message': 'Too many requests. Try again shortly.'},
              status: 429);
        }
        recent.add(now);
        hits[ip] = recent;
        return inner(request);
      };
}
