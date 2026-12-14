
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../controllers/api_controller.dart';
import '../middleware/auth_middleware.dart';

Router buildRouter() {
  final router = Router();

  router.get('/', ApiController.home);
  router.get('/favicon.ico', ApiController.favicon);
  router.get('/health', (req) => Response.ok('ok'));

  router.post('/api/auth/register', ApiController.register);
  router.post('/api/auth/login', ApiController.login);
  router.post('/api/auth/google', ApiController.google);
  router.post('/api/auth/logout', ApiController.logout);
  router.post('/api/auth/forgot-password', ApiController.forgot);
  router.post('/api/auth/reset-password', ApiController.reset);

  router.get(
    '/api/auth/me',
    authMiddleware()(ApiController.me),
  );

  router.get('/api/posts', ApiController.feed);
  router.get('/api/posts/<id>', ApiController.getPost);

  router.post(
    '/api/posts',
    authMiddleware()(ApiController.createPost),
  );

  router.delete(
    '/api/posts/<id>',
    (req, id) => authMiddleware()(
      (request) => ApiController.deletePost(request, id),
    )(req),
  );

  router.post(
    '/api/posts/<id>/comments',
    (req, id) => authMiddleware()(
      (request) => ApiController.comment(request, id),
    )(req),
  );

  router.patch(
    '/api/comments/<id>',
    (req, id) => authMiddleware()(
      (request) => ApiController.editComment(request, id),
    )(req),
  );

  router.delete(
    '/api/comments/<id>',
    (req, id) => authMiddleware()(
      (request) => ApiController.deleteComment(request, id),
    )(req),
  );

  router.post(
    '/api/posts/<id>/reactions',
    (req) => authMiddleware()(
      (request) => ApiController.reactPost(
        request,
        request.params['id']!,
      ),
    )(req),
  );

  router.post(
    '/api/comments/<id>/reactions',
    (req, id) => authMiddleware()(
      (request) => ApiController.reactComment(request, id),
    )(req),
  );

  router.post(
    '/api/uploads/images',
    authMiddleware()(ApiController.upload),
  );

  router.get(
    '/api/admin/users',
    authMiddleware(adminOnly: true)(
      ApiController.listAdminUsers,
    ),
  );

  router.patch(
    '/api/admin/users/<id>/role',
    (req, id) => authMiddleware(adminOnly: true)(
      (request) => ApiController.updateUserRole(request, id),
    )(req),
  );

  router.post(
    '/api/admin/moderation/run',
    authMiddleware(adminOnly: true)(ApiController.moderate),
  );

  router.all('/<ignored|.*>', ApiController.notFound);

  return router;
}
