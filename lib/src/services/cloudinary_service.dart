import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import '../config/env.dart';

class CloudinaryService {
  static Future<Map<String, dynamic>> upload(
      {required List<int> bytes, required String filename}) async {
    if (Env.cloudName.isEmpty ||
        Env.cloudKey.isEmpty ||
        Env.cloudSecret.isEmpty) {
      throw StateError('Cloudinary is not configured');
    }
    final timestamp =
        (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
    final params = 'folder=whatnow&timestamp=$timestamp${Env.cloudSecret}';
    final signature = sha1.convert(utf8.encode(params)).toString();
    final request = http.MultipartRequest(
        'POST',
        Uri.parse(
            'https://api.cloudinary.com/v1_1/${Env.cloudName}/image/upload'))
      ..fields['api_key'] = Env.cloudKey
      ..fields['timestamp'] = timestamp
      ..fields['folder'] = 'whatnow'
      ..fields['signature'] = signature
      ..files
          .add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final response = await request.send();
    final text = await response.stream.bytesToString();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('Image upload failed');
    }
    return Map<String, dynamic>.from(jsonDecode(text) as Map);
  }
}
