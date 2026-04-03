// lib/models/character.dart
class Character {
  final int id;
  final String name;
  final String role; // "Main" or "Supporting"
  final String? imageUrl;
  String? age;
  String? birthday;
  String? height;
  String? about;

  String? japaneseVoiceActor;
  String? englishVoiceActor;
  String? englishVoiceActorImage;
  String? japaneseVoiceActorImage;

  Character({
    required this.id,
    required this.name,
    required this.role,
    this.imageUrl,
    this.age,
    this.about,
    this.height,
    this.birthday,
    this.englishVoiceActor,
    this.japaneseVoiceActor,
    this.englishVoiceActorImage,
    this.japaneseVoiceActorImage,
  });

  factory Character.fromJson(Map<String, dynamic> json) {
    final characterData = json['character'] as Map<String, dynamic>;
    final images = characterData['images'] as Map<String, dynamic>?;
    final jpg = images?['jpg'] as Map<String, dynamic>?;

    return Character(
      id: characterData['mal_id'] as int,
      name: characterData['name'] as String? ?? 'Unknown',
      role: json['role'] as String? ?? 'Unknown',
      imageUrl: jpg?['image_url'] as String?,
    );
  }
}
