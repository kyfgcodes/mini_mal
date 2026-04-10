// lib/models/character.dart
class Character {
  final int id;
  final String name;
  final String? role;
  final String? imageUrl;
  final List<VoiceActor> voiceActors; // Single list for all voice actors

  // Full details fields
  String? age;
  String? birthday;
  String? height;
  String? about;

  Character({
    required this.id,
    required this.name,
    this.role,
    this.imageUrl,
    this.voiceActors = const [],
    this.age,
    this.birthday,
    this.height,
    this.about,
  });

  factory Character.fromJson(Map<String, dynamic> json) {
    final character = json['character'] as Map<String, dynamic>;
    final List<dynamic>? voiceActorsList =
        json['voice_actors'] as List<dynamic>?;

    List<VoiceActor> voiceActors = [];

    // Parse voice actors if available
    if (voiceActorsList != null) {
      for (var va in voiceActorsList) {
        final vaMap = va as Map<String, dynamic>;
        final person = vaMap['person'] as Map<String, dynamic>?;

        if (person != null) {
          voiceActors.add(
            VoiceActor(
              name: person['name'] as String? ?? 'Unknown',
              imageUrl: person['images']?['jpg']?['image_url'] as String?,
              language: vaMap['language'] as String? ?? 'Unknown',
            ),
          );
        }
      }
    }

    return Character(
      id: character['mal_id'] as int,
      name: character['name'] as String,
      role: json['role'] as String?,
      imageUrl: character['images']?['jpg']?['image_url'] as String?,
      voiceActors: voiceActors,
    );
  }

  // Helper property to check if character has any voice actors
  bool get hasVoiceActors => voiceActors.isNotEmpty;
}

class VoiceActor {
  final String name;
  final String? imageUrl;
  final String language;

  VoiceActor({
    required this.name,
    this.imageUrl,
    required this.language,
  });
}
