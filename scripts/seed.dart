import 'package:whatnow_backend/src/config/database.dart';
import 'package:whatnow_backend/src/config/env.dart';
import 'package:whatnow_backend/src/utils/auth.dart';

Future<void> main() async {
  if (Env.adminEmails.isEmpty || Env.adminSeedPassword.length < 12) {
    throw StateError(
        'Set ADMIN_EMAILS and an ADMIN_SEED_PASSWORD with at least 12 characters');
  }
  await Database.connect(Env.mongoUri);
  final email = Env.adminEmails.first;
  final existing = await Database.users.findOne({'email': email});
  if (existing == null) {
    await Database.users.insertOne({
      '_id': 'seed-admin',
      'name': 'WhatNow Admin',
      'email': email,
      'passwordHash': Auth.hashPassword(Env.adminSeedPassword),
      'role': 'admin',
      'provider': 'password',
      'status': 'active',
      'createdAt': DateTime.now().toUtc()
    });
  } else {
    await Database.users.updateOne({
      'email': email
    }, {
      '\$set': {'role': 'admin'}
    });
  }
  await Database.close();
}
