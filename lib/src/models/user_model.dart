class UserModel {
  final String id;
  final String name;
  final String email;
  final String role;
  final String? avatarUrl;
  const UserModel(
      {required this.id,
      required this.name,
      required this.email,
      required this.role,
      this.avatarUrl});
  factory UserModel.fromMap(Map<String, dynamic> map) => UserModel(
      id: map['_id']?.toString() ?? map['id'].toString(),
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      role: map['role'] ?? 'member',
      avatarUrl: map['avatarUrl']);
  Map<String, dynamic> toPublicMap() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        'avatarUrl': avatarUrl
      };
}
