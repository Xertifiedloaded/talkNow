class PostModel {
  final String id, title, content, category, authorId, status;
  final List<String> images;
  final int commentCount;
  final DateTime createdAt;
  const PostModel(
      {required this.id,
      required this.title,
      required this.content,
      required this.category,
      required this.authorId,
      required this.status,
      required this.images,
      required this.commentCount,
      required this.createdAt});
  factory PostModel.fromMap(Map<String, dynamic> m) => PostModel(
      id: m['_id'].toString(),
      title: m['title'] ?? '',
      content: m['content'] ?? '',
      category: m['category'] ?? 'General',
      authorId: m['authorId']?.toString() ?? '',
      status: m['status'] ?? 'published',
      images: List<String>.from(m['images'] ?? []),
      commentCount: m['commentCount'] ?? 0,
      createdAt:
          DateTime.tryParse(m['createdAt'].toString()) ?? DateTime.now());
}
