import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../config/database.dart';
import '../config/env.dart';

class CommunityService {
  static Map<String, dynamic> publicUser(Map user) => {
        'id': user['_id'],
        'name': user['name'],
        'avatarUrl': user['avatarUrl'],
        'role': user['role']
      };
  static Future<List<Map<String, dynamic>>> feed(
      {int page = 1, int limit = 20, String? search, String? category}) async {
    final filter = <String, dynamic>{'status': 'published'};
    if (category != null && category.isNotEmpty) filter['category'] = category;
    if (search != null && search.isNotEmpty) {
      filter['\$text'] = {'\$search': search};
    }
    final docs = await Database.posts.find(filter).toList();
    docs.sort((a, b) =>
        (b['createdAt'] as DateTime).compareTo(a['createdAt'] as DateTime));
    return docs
        .skip((page - 1) * limit)
        .take(limit)
        .map((d) => Map<String, dynamic>.from(d)..remove('authorId'))
        .toList();
  }

  static Future<Map<String, dynamic>> createPost(Map data, Map user) async {
    final title = (data['title'] ?? '').toString().trim();
    final content = (data['content'] ?? '').toString().trim();
    if (title.length < 5 || content.length < 5) {
      throw ArgumentError('A title and question are required');
    }
    final doc = {
      '_id': const Uuid().v4(),
      'title': title,
      'content': content,
      'category': data['category'] ?? 'General',
      'images': data['images'] ?? [],
      'authorId': user['_id'],
      'author': publicUser(user),
      'status': 'published',
      'reactions': <String, int>{},
      'reactionUsers': <String, List<String>>{},
      'commentCount': 0,
      'createdAt': DateTime.now().toUtc(),
      'updatedAt': DateTime.now().toUtc()
    };
    await Database.posts.insertOne(doc);
    return doc;
  }

  static Future<Map<String, dynamic>?> createComment(
      String postId, Map data, Map user) async {
    final post =
        await Database.posts.findOne({'_id': postId, 'status': 'published'});
    if (post == null) return null;
    final content = (data['content'] ?? '').toString().trim();
    if (content.isEmpty) throw ArgumentError('Comment cannot be empty');
    final parentId = data['parentId'];
    if (parentId != null &&
        await Database.comments.findOne({
              '_id': parentId,
              'postId': postId,
              'status': {'\$ne': 'deleted'}
            }) ==
            null) {
      throw ArgumentError('Parent comment not found');
    }
    final doc = {
      '_id': const Uuid().v4(),
      'postId': postId,
      'parentId': parentId,
      'content': content,
      'images': data['images'] ?? [],
      'authorId': user['_id'],
      'author': publicUser(user),
      'status': 'published',
      'reactions': <String, int>{},
      'reactionUsers': <String, List<String>>{},
      'createdAt': DateTime.now().toUtc(),
      'updatedAt': DateTime.now().toUtc()
    };
    await Database.comments.insertOne(doc);
    await Database.posts.updateOne({
      '_id': postId
    }, {
      '\$inc': {'commentCount': 1}
    });
    return doc;
  }

  static Future<bool> react(
      String collection, String id, String userId, String reaction) async {
    const allowed = ['like', 'love', 'helpful', 'dislike'];
    if (!allowed.contains(reaction)) {
      throw ArgumentError('Unsupported reaction');
    }
    final col = collection == 'posts' ? Database.posts : Database.comments;
    final item = await col.findOne({'_id': id});
    if (item == null) return false;
    final users = Map<String, dynamic>.from(item['reactionUsers'] ?? {});
    final list = List<String>.from(users[reaction] ?? []);
    if (list.contains(userId)) {
      list.remove(userId);
    } else {
      list.add(userId);
    }
    users[reaction] = list;
    final counts = <String, int>{};
    users.forEach((k, v) => counts[k] = (v as List).length);
    await col.updateOne({
      '_id': id
    }, {
      '\$set': {
        'reactionUsers': users,
        'reactions': counts,
        'updatedAt': DateTime.now().toUtc()
      }
    });
    return true;
  }

  static Future<Map<String, dynamic>> moderate() async {
    final pending =
        await Database.comments.find({'status': 'published'}).toList();
    var changed = 0;
    if (Env.openAiKey.isEmpty) {
      throw StateError('OPENAI_API_KEY is not configured');
    }
    for (final comment in pending) {
      final response = await http.post(
          Uri.https('api.openai.com', '/v1/chat/completions'),
          headers: {
            'authorization': 'Bearer ${Env.openAiKey}',
            'content-type': 'application/json'
          },
          body: jsonEncode({
            'model': Env.openAiModel,
            'temperature': 0,
            'response_format': {'type': 'json_object'},
            'messages': [
              {
                'role': 'system',
                'content':
                    'You moderate a Nigerian public community forum. Review the comment for harassment, hate, threats, doxxing, spam, scams, sexual exploitation, and abusive language. Do not remove ordinary criticism, disagreement, slang, or Nigerian Pidgin. Return JSON only: {"action":"keep"|"sanitize"|"hide","text":"safe edited text or original text","reason":"brief reason"}. Preserve meaning when sanitizing.'
              },
              {'role': 'user', 'content': comment['content']}
            ]
          }));
      if (response.statusCode != 200) continue;
      final outer = jsonDecode(response.body) as Map;
      final result =
          jsonDecode(outer['choices'][0]['message']['content']) as Map;
      final action = result['action'];
      if (action == 'hide') {
        await Database.comments.updateOne({
          '_id': comment['_id']
        }, {
          '\$set': {
            'status': 'hidden',
            'moderationReason': result['reason'],
            'moderatedAt': DateTime.now().toUtc()
          }
        });
        changed++;
      } else if (action == 'sanitize' && result['text'] is String) {
        await Database.comments.updateOne({
          '_id': comment['_id']
        }, {
          '\$set': {
            'content': result['text'],
            'moderationReason': result['reason'],
            'moderatedAt': DateTime.now().toUtc()
          }
        });
        changed++;
      }
    }
    final run = {
      'createdAt': DateTime.now().toUtc(),
      'scanned': pending.length,
      'changed': changed
    };
    await Database.moderationRuns.insertOne(run);
    return run;
  }
}
