import 'dart:convert';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dbcrypt/dbcrypt.dart';
import '../config/env.dart';

class Auth {
  static String hashPassword(String password) =>
      DBCrypt().hashpw(password, DBCrypt().gensalt());
  static bool verifyPassword(String password, String hash) =>
      DBCrypt().checkpw(password, hash);
  static String token(Map<String, dynamic> user) => JWT({
        'sub': user['_id'].toString(),
        'role': user['role'] ?? 'member',
        'email': user['email']
      }, issuer: 'whatnow')
          .sign(SecretKey(Env.jwtSecret), expiresIn: const Duration(days: 14));
  static Map<String, dynamic>? decode(String token) {
    try {
      final jwt = JWT.verify(token, SecretKey(Env.jwtSecret));
      return Map<String, dynamic>.from(jwt.payload as Map);
    } catch (_) {
      return null;
    }
  }

  static String encodeCookie(String token) =>
      'whatnow_session=$token; Path=/; HttpOnly; ${Env.secureCookies ? 'Secure; ' : ''}SameSite=Lax; Max-Age=1209600';
  static String clearCookie() =>
      'whatnow_session=; Path=/; HttpOnly; ${Env.secureCookies ? 'Secure; ' : ''}SameSite=Lax; Max-Age=0';
  static String randomToken(String input) =>
      base64Url.encode(utf8.encode(input)).replaceAll('=', '');
}
