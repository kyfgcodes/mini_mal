// lib/models/voice_actor.dart

import 'package:flutter/foundation.dart';

class VoiceActorBasicInfo {
  final int id;
  final String name;
  final String? imageUrl;

  VoiceActorBasicInfo({
    required this.id,
    required this.name,
    this.imageUrl,
  });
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
