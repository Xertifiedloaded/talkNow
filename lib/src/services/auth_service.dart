import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../config/database.dart';
import '../config/env.dart';
import '../utils/auth.dart';

class AuthService {
  static Future<Map<String, dynamic>> register(
    Map<String, dynamic> data,
  ) async {
    final name = (data['name'] ?? '').toString().trim();
    final email = (data['email'] ?? '').toString().trim().toLowerCase();
    final password = (data['password'] ?? '').toString();

    final requestedRole =
        (data['role'] ?? 'member').toString().trim().toLowerCase();

    if (name.length < 2 || !email.contains('@') || password.length < 8) {
      throw ArgumentError(
        'Enter a valid name, email and password of at least 8 characters',
      );
    }

    const allowedRoles = {'member', 'admin'};

    if (!allowedRoles.contains(requestedRole)) {
      throw ArgumentError(
        'Invalid role. Allowed roles: member, admin',
      );
    }

    if (await Database.users.findOne({'email': email}) != null) {
      throw StateError('An account with this email already exists');
    }

    final now = DateTime.now().toUtc();

    final user = <String, dynamic>{
      '_id': const Uuid().v4(),
      'name': name,
      'email': email,
      'passwordHash': Auth.hashPassword(password),
      'role': requestedRole,
      'provider': 'password',
      'avatarUrl': null,
      'status': 'active',
      'createdAt': now,
      'updatedAt': now,
    };

    await Database.users.insertOne(user);

    return user;
  }

  static Future<Map<String, dynamic>?> login(
    String email,
    String password,
  ) async {
    final user = await Database.users.findOne({
      'email': email.trim().toLowerCase(),
    });

    if (user == null ||
        user['status'] == 'suspended' ||
        user['passwordHash'] == null ||
        !Auth.verifyPassword(password, user['passwordHash'])) {
      return null;
    }

    return user;
  }

  static Future<Map<String, dynamic>> googleLogin(String idToken) async {
    final response = await http.get(
      Uri.https(
        'oauth2.googleapis.com',
        '/tokeninfo',
        {'id_token': idToken},
      ),
    );

    if (response.statusCode != 200) {
      throw ArgumentError('Google identity could not be verified');
    }

    final claims = jsonDecode(response.body) as Map<String, dynamic>;

    if (Env.googleClientId.isNotEmpty && claims['aud'] != Env.googleClientId) {
      throw ArgumentError('Google token audience mismatch');
    }

    if (claims['email_verified']?.toString() != 'true') {
      throw ArgumentError('Google email is not verified');
    }

    final email = claims['email'].toString().trim().toLowerCase();

    var user = await Database.users.findOne({'email': email});

    if (user == null) {
      final now = DateTime.now().toUtc();

      user = <String, dynamic>{
        '_id': const Uuid().v4(),
        'name': claims['name'] ?? 'WhatNow member',
        'email': email,
        'passwordHash': null,
        'provider': 'google',
        'googleSub': claims['sub'],
        'avatarUrl': claims['picture'],
        'role': 'member',
        'status': 'active',
        'createdAt': now,
        'updatedAt': now,
      };

      await Database.users.insertOne(user);
    } else if (user['status'] == 'suspended') {
      throw StateError('Account suspended');
    }

    return user;
  }

  static Future<String?> requestReset(String email) async {
    final user = await Database.users.findOne({
      'email': email.trim().toLowerCase(),
    });

    if (user == null) {
      return null;
    }

    final raw = const Uuid().v4() + const Uuid().v4();
    final hash = sha256.convert(utf8.encode(raw)).toString();

    await Database.passwordResets.deleteMany({
      'userId': user['_id'],
    });

    await Database.passwordResets.insertOne({
      'userId': user['_id'],
      'tokenHash': hash,
      'expiresAt': DateTime.now().toUtc().add(
            const Duration(minutes: 30),
          ),
    });

    if (Env.sendGridKey.isNotEmpty && Env.mailFrom.isNotEmpty) {
      final link = '${Env.appOrigin}/reset-password?token=$raw';

      final sent = await http.post(
        Uri.https('api.sendgrid.com', '/v3/mail/send'),
        headers: {
          'authorization': 'Bearer ${Env.sendGridKey}',
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'personalizations': [
            {
              'to': [
                {'email': user['email']},
              ],
            },
          ],
          'from': {'email': Env.mailFrom},
          'subject': 'Reset your WhatNow password',
          'content': [
            {
              'type': 'text/plain',
              'value':
                  'Use this link within 30 minutes to reset your password: $link',
            },
          ],
        }),
      );

      if (sent.statusCode < 200 || sent.statusCode >= 300) {
        throw StateError('Password reset email could not be sent');
      }

      return null;
    }

    if (Env.appEnv == 'production') {
      throw StateError('Password reset email service is not configured');
    }

    return raw;
  }

  static Future<void> resetPassword(
    String token,
    String password,
  ) async {
    if (password.length < 8) {
      throw ArgumentError('Password must contain at least 8 characters');
    }

    final hash = sha256.convert(utf8.encode(token)).toString();

    final record = await Database.passwordResets.findOne({
      'tokenHash': hash,
      'expiresAt': {
        '\$gt': DateTime.now().toUtc(),
      },
    });

    if (record == null) {
      throw ArgumentError('Reset link is invalid or expired');
    }

    await Database.users.updateOne(
      {'_id': record['userId']},
      {
        '\$set': {
          'passwordHash': Auth.hashPassword(password),
          'provider': 'password',
          'updatedAt': DateTime.now().toUtc(),
        },
      },
    );

    await Database.passwordResets.deleteMany({
      'userId': record['userId'],
    });
  }
}
