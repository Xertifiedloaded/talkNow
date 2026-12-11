import '../config/database.dart';

class CommunityRepository {
  Future<Map<String, dynamic>?> findPost(String id) =>
      Database.posts.findOne({'_id': id});
    Future<List<Map<String, dynamic>>> findComments(String postId) async {
        final comments = await Database.comments
                .find({'postId': postId, 'status': 'published'})
                .toList();
        comments.sort((a, b) => DateTime.parse(a['createdAt'].toString())
                .compareTo(DateTime.parse(b['createdAt'].toString())));
        return comments;
    }
  Future<Map<String, dynamic>?> findUserByEmail(String email) =>
      Database.users.findOne({'email': email.toLowerCase()});
}
