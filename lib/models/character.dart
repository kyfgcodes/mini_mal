// lib/models/character.dart
class Character {
  final int malId;
  final String name;
  final String role; // "Main" or "Supporting"
  final String? imageUrl;

  Character({
    required this.malId,
    required this.name,
    required this.role,
    this.imageUrl,
  });

  factory Character.fromJson(Map<String, dynamic> json) {
    final characterData = json['character'] as Map<String, dynamic>;
    final images = characterData['images'] as Map<String, dynamic>?;
    final jpg = images?['jpg'] as Map<String, dynamic>?;

    return Character(
      malId: characterData['mal_id'] as int,
      name: characterData['name'] as String? ?? 'Unknown',
      role: json['role'] as String? ?? 'Unknown',
      imageUrl: jpg?['image_url'] as String?,
    );
  }
}
