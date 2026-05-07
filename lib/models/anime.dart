import 'package:flutter/material.dart';

class Anime {
  Anime({
    required this.id,
    this.englishTitle,
    this.romajiTitle,
    required this.title,
    required this.mainPicture,
    this.numEpisodesWatched,
    this.numTotalEpisodes,
    this.currentList,
    this.score,

    required this.inList,
    this.hasDub = false,
    this.globalScore,
    this.rank,
    this.mediaType,
    this.airingStatus,
    this.start_date,
    this.end_date,
    this.studio,
    this.genres = const [],
    this.episodeLength,
    this.relatedAnime,
    this.updatedAt,

    // required this.altTitles,

    // required this.rank,
    // required this.popularity,
    // required this.nsfw,
    // required this.status,
    // required this.genres,
    // required this.userListStatus,
    // required this.numEpisodes,
    // required this.rating,
  });

  final int id;
  final int? score;
  final String? englishTitle;
  final String? romajiTitle;
  final String title;
  final String? currentList;
  final Map<String, dynamic> mainPicture;
  final bool inList;
  final int? rank;
  final String? mediaType;
  final String? airingStatus;
  final String? studio;

  int? numEpisodesWatched; // from list_status
  final int? numTotalEpisodes;
  bool hasDub;
  final double? globalScore;
  final String? start_date;
  final String? end_date;
  final List<dynamic> genres;
  final int? episodeLength;
  final List<RelatedAnime>? relatedAnime;
  final DateTime? updatedAt;

  // final List<String> altTitles;

  // final String rank;
  // final String popularity;
  // final bool nsfw;
  // final String status;
  // final List<String> genres;
  // final String userListStatus;
  // final String numEpisodes;
  // final String rating;

  // Helper method to get genre names as strings
  List<String> get genreNames {
    final List<String> names = [];
    for (final genre in genres) {
      if (genre is Map<String, dynamic>) {
        final name = genre['name'] as String?;
        if (name != null && name.isNotEmpty) {
          names.add(name);
        }
      } else if (genre is String) {
        names.add(genre);
      }
    }
    return names;
  }

  String get displayListName {
    if (currentList == null) return 'Not in list';

    switch (currentList) {
      case 'watching':
        return 'Watching';
      case 'plan_to_watch':
        return 'Plan to Watch';
      case 'completed':
        return 'Completed';
      case 'on_hold':
        return 'On Hold';
      case 'dropped':
        return 'Dropped';
      default:
        return currentList!
            .split('_')
            .map((w) => w[0].toUpperCase() + w.substring(1))
            .join(' ');
    }
  }
}

class RelatedAnime {
  final int id;
  final String title;
  final String? romajiTitle;
  final String? imageUrl;
  final String? englishTitle;
  final String relationType; // e.g., "Sequel", "Prequel", "Spin-off", etc.

  RelatedAnime({
    required this.id,
    required this.title,
    this.romajiTitle,
    this.imageUrl,
    this.englishTitle,
    required this.relationType,
  });

  factory RelatedAnime.fromJson(Map<String, dynamic> json) {
    final altTitles =
        json['node']?['alternative_titles'] as Map<String, dynamic>?;
    return RelatedAnime(
      id: json['mal_id'] as int,
      title: json['title'] as String? ?? 'Unknown',
      imageUrl: json['images']?['jpg']?['image_url'] as String?,
      relationType: json['relation_type'] as String? ?? 'Related',
      englishTitle: altTitles?['en'] as String?,
      romajiTitle: altTitles?['ja'] as String?, // Add this
    );
  }
}

//curl 'https://api.myanimelist.net/v2/anime/30230?fields=id,title,main_picture,alternative_titles,start_date,
//end_date,synopsis,mean,rank,popularity,num_list_users,num_scoring_users,nsfw,created_at,updated_at
//,media_type,status,genres,my_list_status,num_episodes,start_season,broadcast,
//source,average_episode_duration,rating,pictures,background,related_anime,related_manga,
//recommendations,studios,statistics' \
