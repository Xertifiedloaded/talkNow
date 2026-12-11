class CommentModel {
  final String id, postId, content, authorId;
  final String? parentId;
  final List<String> images;
  const CommentModel(
      {required this.id,
      required this.postId,
      required this.content,
      required this.authorId,
      this.parentId,
      this.images = const []});
  factory CommentModel.fromMap(Map<String, dynamic> m) => CommentModel(
      id: m['_id'].toString(),
      postId: m['postId'].toString(),
      content: m['content'] ?? '',
      authorId: m['authorId']?.toString() ?? '',
      parentId: m['parentId']?.toString(),
      images: List<String>.from(m['images'] ?? []));
}
