import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../controllers/api_controller.dart';
import '../middleware/auth_middleware.dart';

Router buildRouter() {
  final r = Router();
  r.get('/health', (req) => Response.ok('ok'));
  r.post('/api/auth/register', ApiController.register);
  r.post('/api/auth/login', ApiController.login);
  r.post('/api/auth/google', ApiController.google);
  r.post('/api/auth/logout', ApiController.logout);
  r.post('/api/auth/forgot-password', ApiController.forgot);
  r.post('/api/auth/reset-password', ApiController.reset);
  r.get('/api/auth/me', authMiddleware()(ApiController.me));
  r.get('/api/posts', ApiController.feed);
  r.get('/api/posts/<id>', ApiController.getPost);
  r.post('/api/posts', authMiddleware()(ApiController.createPost));
  r.delete(
      '/api/posts/<id>',
      (req, id) => authMiddleware()(
          (request) => ApiController.deletePost(request, id))(req));
  r.post(
      '/api/posts/<id>/comments',
      (req, id) => authMiddleware()(
          (request) => ApiController.comment(request, id))(req));
  r.patch(
      '/api/comments/<id>',
      (req, id) => authMiddleware()(
          (request) => ApiController.editComment(request, id))(req));
  r.delete(
      '/api/comments/<id>',
      (req, id) => authMiddleware()(
          (request) => ApiController.deleteComment(request, id))(req));
  r.post(
      '/api/posts/<id>/reactions',
      authMiddleware()(
          (req) => ApiController.reactPost(req, req.params['id']!)));
  r.post(
      '/api/comments/<id>/reactions',
      (req, id) => authMiddleware()(
          (request) => ApiController.reactComment(request, id))(req));
  r.post('/api/uploads/images', authMiddleware()(ApiController.upload));
  r.post('/api/admin/moderation/run',
      authMiddleware(adminOnly: true)(ApiController.moderate));
  return r;
}
