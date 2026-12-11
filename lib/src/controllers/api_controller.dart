import 'dart:convert';
import 'dart:typed_data';
import 'package:shelf/shelf.dart';
import '../config/database.dart';
import '../config/env.dart';
import '../services/auth_service.dart';
import '../services/community_service.dart';
import '../services/cloudinary_service.dart';
import '../utils/auth.dart';
import '../utils/http.dart';

class ApiController {
  static Map user(Request r) => r.context['user'] as Map;
  static Future<Response> register(Request r) async {
    final u = await AuthService.register(await bodyJson(r));
    final token = Auth.token(u);
    return jsonResponse(
        {'user': CommunityService.publicUser(u), 'accessToken': token},
        status: 201,
        headers: {'set-cookie': Auth.encodeCookie(token)});
  }
  static Future<Response> login(Request r) async {
    final b = await bodyJson(r);
    final u = await AuthService.login(
        (b['email'] ?? '').toString(), (b['password'] ?? '').toString());
    if (u == null) {
      return jsonResponse({'message': 'Invalid email or password'},
          status: 401);
    }
    final token = Auth.token(u);
    return jsonResponse(
        {'user': CommunityService.publicUser(u), 'accessToken': token},
        headers: {'set-cookie': Auth.encodeCookie(token)});
  }

  static Future<Response> google(Request r) async {
    final b = await bodyJson(r);
    final u = await AuthService.googleLogin((b['idToken'] ?? '').toString());
    final token = Auth.token(u);
    return jsonResponse(
        {'user': CommunityService.publicUser(u), 'accessToken': token},
        headers: {'set-cookie': Auth.encodeCookie(token)});
  }

  static Response logout(Request r) => jsonResponse({'message': 'Logged out'},
      headers: {'set-cookie': Auth.clearCookie()});
  static Response me(Request r) =>
      jsonResponse({'user': CommunityService.publicUser(user(r))});
  static Future<Response> forgot(Request r) async {
    final b = await bodyJson(r);
    final token = await AuthService.requestReset((b['email'] ?? '').toString());
    return jsonResponse({
      'message': 'If the account exists, reset instructions have been issued',
      if (token != null && Env.appEnv == 'development')
        'developmentResetToken': token
    });
  }

  static Future<Response> reset(Request r) async {
    final b = await bodyJson(r);
    await AuthService.resetPassword(
        (b['token'] ?? '').toString(), (b['password'] ?? '').toString());
    return jsonResponse({'message': 'Password updated'});
  }

  static Future<Response> feed(Request r) async {
    final q = r.url.queryParameters;
    final page = int.tryParse(q['page'] ?? '1') ?? 1;
    final docs = await CommunityService.feed(
        page: page.clamp(1, 100000),
        limit: (int.tryParse(q['limit'] ?? '20') ?? 20).clamp(1, 50),
        search: q['search'],
        category: q['category']);
    return jsonResponse({'posts': docs, 'page': page});
  }

  static Future<Response> createPost(Request r) async => jsonResponse(
      {'post': await CommunityService.createPost(await bodyJson(r), user(r))},
      status: 201);
  static Future<Response> getPost(Request r, String id) async {
    final post =
        await Database.posts.findOne({'_id': id, 'status': 'published'});
    if (post == null) {
      return jsonResponse({'message': 'Post not found'}, status: 404);
    }
    final comments = await Database.comments
        .find({'postId': id, 'status': 'published'}).toList();
    comments.sort((a, b) => DateTime.parse(a['createdAt'].toString())
        .compareTo(DateTime.parse(b['createdAt'].toString())));
    return jsonResponse({'post': post, 'comments': comments});
  }

  static Future<Response> deletePost(Request r, String id) async {
    final post = await Database.posts.findOne({'_id': id});
    if (post == null) {
      return jsonResponse({'message': 'Post not found'}, status: 404);
    }
    if (post['authorId'] != user(r)['_id'] && user(r)['role'] != 'admin') {
      return jsonResponse({'message': 'Not allowed'}, status: 403);
    }
    await Database.posts.updateOne({
      '_id': id
    }, {
      '\$set': {'status': 'deleted', 'deletedAt': DateTime.now().toUtc()}
    });
    return jsonResponse({'message': 'Post deleted'});
  }

  static Future<Response> comment(Request r, String id) async {
    final c =
        await CommunityService.createComment(id, await bodyJson(r), user(r));
    if (c == null) {
      return jsonResponse({'message': 'Post not found'}, status: 404);
    }
    return jsonResponse({'comment': c}, status: 201);
  }

  static Future<Response> editComment(Request r, String id) async {
    final c =
        await Database.comments.findOne({'_id': id, 'status': 'published'});
    if (c == null) {
      return jsonResponse({'message': 'Comment not found'}, status: 404);
    }
    if (c['authorId'] != user(r)['_id'] && user(r)['role'] != 'admin') {
      return jsonResponse({'message': 'Not allowed'}, status: 403);
    }
    final b = await bodyJson(r);
    final content = (b['content'] ?? '').toString().trim();
    if (content.isEmpty) {
      return jsonResponse({'message': 'Comment cannot be empty'}, status: 400);
    }
    await Database.comments.updateOne({
      '_id': id
    }, {
      '\$set': {
        'content': content,
        'edited': true,
        'updatedAt': DateTime.now().toUtc()
      }
    });
    return jsonResponse({'message': 'Comment updated'});
  }

  static Future<Response> deleteComment(Request r, String id) async {
    final c =
        await Database.comments.findOne({'_id': id, 'status': 'published'});
    if (c == null) {
      return jsonResponse({'message': 'Comment not found'}, status: 404);
    }
    if (c['authorId'] != user(r)['_id'] && user(r)['role'] != 'admin') {
      return jsonResponse({'message': 'Not allowed'}, status: 403);
    }
    await Database.comments.updateOne({
      '_id': id
    }, {
      '\$set': {
        'status': 'deleted',
        'content': '[deleted]',
        'deletedAt': DateTime.now().toUtc()
      }
    });
    await Database.posts.updateOne({
      '_id': c['postId']
    }, {
      '\$inc': {'commentCount': -1}
    });
    return jsonResponse({'message': 'Comment deleted'});
  }

  static Future<Response> reactPost(Request r, String id) async {
    final b = await bodyJson(r);
    final ok = await CommunityService.react(
        'posts', id, user(r)['_id'], (b['reaction'] ?? 'like').toString());
    return jsonResponse({'success': ok}, status: ok ? 200 : 404);
  }

  static Future<Response> reactComment(Request r, String id) async {
    final b = await bodyJson(r);
    final ok = await CommunityService.react(
        'comments', id, user(r)['_id'], (b['reaction'] ?? 'like').toString());
    return jsonResponse({'success': ok}, status: ok ? 200 : 404);
  }

  static Future<Response> upload(Request r) async {
    final b = await bodyJson(r);
    final encoded = (b['base64'] ?? '')
        .toString()
        .replaceFirst(RegExp(r'^data:image/[^;]+;base64,'), '');
    final bytes = base64Decode(encoded);
    if (bytes.length > 8 * 1024 * 1024) {
      return jsonResponse({'message': 'Maximum image size is 8 MB'},
          status: 413);
    }
    final name = (b['filename'] ?? 'upload.jpg').toString();
    final result = await CloudinaryService.upload(
        bytes: Uint8List.fromList(bytes), filename: name);
    return jsonResponse(
        {'url': result['secure_url'], 'publicId': result['public_id']},
        status: 201);
  }

  static Future<Response> moderate(Request r) async {
    final result = await CommunityService.moderate();
    return jsonResponse({'moderation': result});
  }

  static Response home(Request request) {
    return jsonResponse({
      'success': true,
      'message': 'Welcome to WhatNow API',
      'status': 'running',
      'version': '1.0.0',
    });
  }

  static Response favicon(Request request) {
    return Response(204);
  }

  static Response notFound(Request request, String ignored) {
    return jsonResponse({
      'success': false,
      'message': 'Route not found',
      'path': request.url.path,
      'method': request.method,
    }, status: 404);
  }
}
