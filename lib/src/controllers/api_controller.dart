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
    final body = await bodyJson(r);

    final name = (body['name'] ?? '').toString().trim();
    final email = (body['email'] ?? '').toString().trim();
    final password = (body['password'] ?? '').toString();

    if (name.length < 2) {
      return jsonResponse(
        {'message': 'Name must contain at least 2 characters'},
        status: 400,
      );
    }

    if (!email.contains('@')) {
      return jsonResponse(
        {'message': 'Enter a valid email address'},
        status: 400,
      );
    }

    if (password.length < 8) {
      return jsonResponse(
        {'message': 'Password must contain at least 8 characters'},
        status: 400,
      );
    }

    final u = await AuthService.register({
      'name': name,
      'email': email,
      'password': password,
      'role': body['role'] ?? 'member',
    });

    final token = Auth.token(u);

    return jsonResponse(
      {
        'user': CommunityService.publicUser(u),
        'accessToken': token,
      },
      status: 201,
      headers: {
        'set-cookie': Auth.encodeCookie(token),
      },
    );
  }

  static Future<Response> login(Request r) async {
    final b = await bodyJson(r);

    final u = await AuthService.login(
      (b['email'] ?? '').toString(),
      (b['password'] ?? '').toString(),
    );

    if (u == null) {
      return jsonResponse(
        {'message': 'Invalid email or password'},
        status: 401,
      );
    }

    final token = Auth.token(u);

    return jsonResponse(
      {
        'user': CommunityService.publicUser(u),
        'accessToken': token,
      },
      headers: {
        'set-cookie': Auth.encodeCookie(token),
      },
    );
  }

  static Future<Response> google(Request r) async {
    final b = await bodyJson(r);
    final u = await AuthService.googleLogin(
      (b['idToken'] ?? '').toString(),
    );
    final token = Auth.token(u);

    return jsonResponse(
      {
        'user': CommunityService.publicUser(u),
        'accessToken': token,
      },
      headers: {
        'set-cookie': Auth.encodeCookie(token),
      },
    );
  }

  static Response logout(Request r) {
    return jsonResponse(
      {'message': 'Logged out'},
      headers: {
        'set-cookie': Auth.clearCookie(),
      },
    );
  }

  static Response me(Request r) {
    return jsonResponse({
      'user': CommunityService.publicUser(user(r)),
    });
  }

  static Future<Response> forgot(Request r) async {
    final b = await bodyJson(r);
    final token = await AuthService.requestReset(
      (b['email'] ?? '').toString(),
    );

    return jsonResponse({
      'message': 'If the account exists, reset instructions have been issued',
      if (token != null && Env.appEnv == 'development')
        'developmentResetToken': token,
    });
  }

  static Future<Response> reset(Request r) async {
    final b = await bodyJson(r);

    await AuthService.resetPassword(
      (b['token'] ?? '').toString(),
      (b['password'] ?? '').toString(),
    );

    return jsonResponse({'message': 'Password updated'});
  }

  static Future<Response> updateUserRole(
    Request r,
    String id,
  ) async {
    final body = await bodyJson(r);
    final newRole = (body['role'] ?? '').toString().trim().toLowerCase();

    const allowedRoles = {'member', 'admin'};

    if (!allowedRoles.contains(newRole)) {
      return jsonResponse(
        {
          'message': 'Invalid role. Allowed roles: member, admin',
        },
        status: 400,
      );
    }

    final targetUser = await Database.users.findOne({'_id': id});

    if (targetUser == null) {
      return jsonResponse(
        {'message': 'User not found'},
        status: 404,
      );
    }

    final activeAdmins = await Database.users.find({
      'role': 'admin',
      'status': {
        '\$ne': 'suspended',
      },
    }).toList();

    if (targetUser['role'] == 'admin' &&
        newRole != 'admin' &&
        activeAdmins.length <= 1) {
      return jsonResponse(
        {
          'message': 'You cannot remove the last active administrator',
        },
        status: 409,
      );
    }

    await Database.users.updateOne(
      {'_id': id},
      {
        '\$set': {
          'role': newRole,
          'updatedAt': DateTime.now().toUtc(),
        },
      },
    );

    final updatedUser = await Database.users.findOne({'_id': id});

    if (updatedUser == null) {
      return jsonResponse(
        {'message': 'User could not be updated'},
        status: 500,
      );
    }

    return jsonResponse({
      'message': 'User role updated successfully',
      'user': CommunityService.publicUser(updatedUser),
    });
  }

static DateTime _userCreatedAt(Map<String, dynamic> user) {
  final value = user['createdAt'];

  if (value is DateTime) return value.toUtc();

  return DateTime.tryParse(value?.toString() ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

static Future<Response> listAdminUsers(Request r) async {
  final query = r.url.queryParameters;

  final page = (int.tryParse(query['page'] ?? '1') ?? 1).clamp(1, 100000);
  final limit = (int.tryParse(query['limit'] ?? '20') ?? 20).clamp(1, 100);
  final search = (query['search'] ?? '').trim().toLowerCase();
  final role = (query['role'] ?? '').trim().toLowerCase();
  final status = (query['status'] ?? '').trim().toLowerCase();

  const allowedRoles = {'', 'member', 'admin'};
  const allowedStatuses = {'', 'active', 'suspended'};

  if (!allowedRoles.contains(role)) {
    return jsonResponse(
      {'message': 'Invalid role filter'},
      status: 400,
    );
  }

  if (!allowedStatuses.contains(status)) {
    return jsonResponse(
      {'message': 'Invalid status filter'},
      status: 400,
    );
  }

  final allUsers = await Database.users.find().toList();

  final filteredUsers = allUsers.where((user) {
    final name = (user['name'] ?? '').toString().toLowerCase();
    final email = (user['email'] ?? '').toString().toLowerCase();
    final userRole = (user['role'] ?? 'member').toString().toLowerCase();
    final userStatus = (user['status'] ?? 'active').toString().toLowerCase();

    final matchesSearch = search.isEmpty ||
        name.contains(search) ||
        email.contains(search);

    final matchesRole = role.isEmpty || userRole == role;

    final matchesStatus = status.isEmpty || userStatus == status;

    return matchesSearch && matchesRole && matchesStatus;
  }).toList();

  filteredUsers.sort(
    (a, b) => _userCreatedAt(b).compareTo(_userCreatedAt(a)),
  );

  final total = filteredUsers.length;
  final totalPages = (total / limit).ceil();
  final start = (page - 1) * limit;

  final paginatedUsers = start >= total
      ? <Map<String, dynamic>>[]
      : filteredUsers.skip(start).take(limit).toList();

  return jsonResponse({
    'success': true,
    'users': paginatedUsers
        .map((user) => CommunityService.publicUser(user))
        .toList(),
    'pagination': {
      'page': page,
      'limit': limit,
      'total': total,
      'totalPages': totalPages,
      'hasNextPage': page < totalPages,
      'hasPreviousPage': page > 1 && totalPages > 0,
    },
    'summary': {
      'totalUsers': allUsers.length,
      'members': allUsers.where(
        (u) => (u['role'] ?? 'member') == 'member',
      ).length,
      'admins': allUsers.where(
        (u) => (u['role'] ?? 'member') == 'admin',
      ).length,
      'active': allUsers.where(
        (u) => (u['status'] ?? 'active') == 'active',
      ).length,
      'suspended': allUsers.where(
        (u) => u['status'] == 'suspended',
      ).length,
    },
  });
}

  static Future<Response> feed(Request r) async {
    final q = r.url.queryParameters;
    final page = int.tryParse(q['page'] ?? '1') ?? 1;

    final docs = await CommunityService.feed(
      page: page.clamp(1, 100000),
      limit: (int.tryParse(q['limit'] ?? '20') ?? 20).clamp(1, 50),
      search: q['search'],
      category: q['category'],
    );

    return jsonResponse({
      'posts': docs,
      'page': page,
    });
  }

  static Future<Response> createPost(Request r) async {
    return jsonResponse(
      {
        'post': await CommunityService.createPost(
          await bodyJson(r),
          user(r),
        ),
      },
      status: 201,
    );
  }

  static Future<Response> getPost(Request r, String id) async {
    final post = await Database.posts.findOne({
      '_id': id,
      'status': 'published',
    });

    if (post == null) {
      return jsonResponse(
        {'message': 'Post not found'},
        status: 404,
      );
    }

    final comments = await Database.comments.find({
      'postId': id,
      'status': 'published',
    }).toList();

    comments.sort(
      (a, b) => DateTime.parse(a['createdAt'].toString()).compareTo(
        DateTime.parse(b['createdAt'].toString()),
      ),
    );

    return jsonResponse({
      'post': post,
      'comments': comments,
    });
  }

  static Future<Response> deletePost(Request r, String id) async {
    final post = await Database.posts.findOne({'_id': id});

    if (post == null) {
      return jsonResponse(
        {'message': 'Post not found'},
        status: 404,
      );
    }

    if (post['authorId'] != user(r)['_id'] && user(r)['role'] != 'admin') {
      return jsonResponse(
        {'message': 'Not allowed'},
        status: 403,
      );
    }

    await Database.posts.updateOne(
      {'_id': id},
      {
        '\$set': {
          'status': 'deleted',
          'deletedAt': DateTime.now().toUtc(),
        },
      },
    );

    return jsonResponse({'message': 'Post deleted'});
  }

  static Future<Response> comment(Request r, String id) async {
    final c = await CommunityService.createComment(
      id,
      await bodyJson(r),
      user(r),
    );

    if (c == null) {
      return jsonResponse(
        {'message': 'Post not found'},
        status: 404,
      );
    }

    return jsonResponse(
      {'comment': c},
      status: 201,
    );
  }

  static Future<Response> editComment(Request r, String id) async {
    final c = await Database.comments.findOne({
      '_id': id,
      'status': 'published',
    });

    if (c == null) {
      return jsonResponse(
        {'message': 'Comment not found'},
        status: 404,
      );
    }

    if (c['authorId'] != user(r)['_id'] && user(r)['role'] != 'admin') {
      return jsonResponse(
        {'message': 'Not allowed'},
        status: 403,
      );
    }

    final b = await bodyJson(r);
    final content = (b['content'] ?? '').toString().trim();

    if (content.isEmpty) {
      return jsonResponse(
        {'message': 'Comment cannot be empty'},
        status: 400,
      );
    }

    await Database.comments.updateOne(
      {'_id': id},
      {
        '\$set': {
          'content': content,
          'edited': true,
          'updatedAt': DateTime.now().toUtc(),
        },
      },
    );

    return jsonResponse({'message': 'Comment updated'});
  }

  static Future<Response> deleteComment(Request r, String id) async {
    final c = await Database.comments.findOne({
      '_id': id,
      'status': 'published',
    });

    if (c == null) {
      return jsonResponse(
        {'message': 'Comment not found'},
        status: 404,
      );
    }

    if (c['authorId'] != user(r)['_id'] && user(r)['role'] != 'admin') {
      return jsonResponse(
        {'message': 'Not allowed'},
        status: 403,
      );
    }

    await Database.comments.updateOne(
      {'_id': id},
      {
        '\$set': {
          'status': 'deleted',
          'content': '[deleted]',
          'deletedAt': DateTime.now().toUtc(),
        },
      },
    );

    await Database.posts.updateOne(
      {'_id': c['postId']},
      {
        '\$inc': {'commentCount': -1},
      },
    );

    return jsonResponse({'message': 'Comment deleted'});
  }

  static Future<Response> reactPost(Request r, String id) async {
    final b = await bodyJson(r);

    final ok = await CommunityService.react(
      'posts',
      id,
      user(r)['_id'],
      (b['reaction'] ?? 'like').toString(),
    );

    return jsonResponse(
      {'success': ok},
      status: ok ? 200 : 404,
    );
  }

  static Future<Response> reactComment(Request r, String id) async {
    final b = await bodyJson(r);

    final ok = await CommunityService.react(
      'comments',
      id,
      user(r)['_id'],
      (b['reaction'] ?? 'like').toString(),
    );

    return jsonResponse(
      {'success': ok},
      status: ok ? 200 : 404,
    );
  }

  static Future<Response> upload(Request r) async {
    final b = await bodyJson(r);

    final encoded = (b['base64'] ?? '').toString().replaceFirst(
          RegExp(r'^data:image/[^;]+;base64,'),
          '',
        );

    final bytes = base64Decode(encoded);

    if (bytes.length > 8 * 1024 * 1024) {
      return jsonResponse(
        {'message': 'Maximum image size is 8 MB'},
        status: 413,
      );
    }

    final name = (b['filename'] ?? 'upload.jpg').toString();

    final result = await CloudinaryService.upload(
      bytes: Uint8List.fromList(bytes),
      filename: name,
    );

    return jsonResponse(
      {
        'url': result['secure_url'],
        'publicId': result['public_id'],
      },
      status: 201,
    );
  }

  static Future<Response> moderate(Request r) async {
    final result = await CommunityService.moderate();

    return jsonResponse({
      'moderation': result,
    });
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
    return jsonResponse(
      {
        'success': false,
        'message': 'Route not found',
        'path': request.url.path,
        'method': request.method,
      },
      status: 404,
    );
  }
}
