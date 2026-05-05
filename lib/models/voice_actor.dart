// lib/models/voice_actor.dart

import 'package:flutter/foundation.dart';

class VoiceActorBasicInfo {
  final int id;
  final String name;
  final String? imageUrl;
  final String? about;

  VoiceActorBasicInfo({
    required this.id,
    required this.name,
    this.imageUrl,
    this.about,
  });

  factory VoiceActorBasicInfo.fromJson(Map<String, dynamic> json) {
    return VoiceActorBasicInfo(
      id: json['mal_id'] as int,
      name: json['name'] as String? ?? 'Unknown',
      imageUrl: json['images']?['jpg']?['image_url'] as String?,
      about: json['about'] as String?,
    );
  }
}

class VoiceActorAnime {
  final int id;
  final String title;
  final String? imageUrl;
  final String role;

  VoiceActorAnime({
    required this.id,
    required this.title,
    this.imageUrl,
    required this.role,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VoiceActorAnime && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
