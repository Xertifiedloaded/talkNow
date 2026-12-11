import 'package:mongo_dart/mongo_dart.dart';

class Database {
  static late Db db;
  static late DbCollection users,
      posts,
      comments,
      passwordResets,
      moderationRuns;
  static Future<void> connect(String uri) async {
    db = await Db.create(uri);
    await db.open();
    users = db.collection('users');
    posts = db.collection('posts');
    comments = db.collection('comments');
    passwordResets = db.collection('password_resets');
    moderationRuns = db.collection('moderation_runs');
    await users.createIndex(keys: {'email': 1}, unique: true, sparse: true);
    await posts.createIndex(keys: {'createdAt': -1});
    await posts.createIndex(keys: {'title': 'text', 'content': 'text'});
    await comments.createIndex(keys: {'postId': 1, 'createdAt': 1});
    await passwordResets.createIndex(keys: {'expiresAt': 1});
  }

  static Future<void> close() async {
    await db.close();
  }
}
