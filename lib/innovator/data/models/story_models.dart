import 'package:innovator/innovator/data/models/feed_models.dart';

/// Stories are served by the feed service (8012), same host as feed media,
/// so reuse [resolveFeedMediaUrl] for every media / thumbnail / avatar path.

class StoryItem {
  const StoryItem({
    required this.id,
    required this.mediaType,
    this.file,
    this.hlsFile,
    this.thumbnail,
    this.caption,
    this.backgroundColor,
    this.durationSeconds = 5,
    this.closeFriendsOnly = false,
    this.viewsCount = 0,
    this.reactionsCount = 0,
    this.isViewed = false,
    this.currentUserReaction,
    this.createdAt,
    this.expiresAt,
  });

  final String id;
  final String mediaType; // image | video | text
  final String? file;
  final String? hlsFile;
  final String? thumbnail;
  final String? caption;
  final String? backgroundColor;
  final int durationSeconds;
  final bool closeFriendsOnly;
  final int viewsCount;
  final int reactionsCount;
  final bool isViewed;
  final String? currentUserReaction;
  final DateTime? createdAt;
  final DateTime? expiresAt;

  bool get isVideo => mediaType.toLowerCase() == 'video';
  bool get isText => mediaType.toLowerCase() == 'text';

  /// Resolved absolute URL for the raw media (empty for text stories).
  String get mediaUrl => resolveFeedMediaUrl(file);

  /// Resolved absolute URL for the HLS playlist, if one has been generated.
  String get hlsUrl => resolveFeedMediaUrl(hlsFile);

  /// Preferred playback URL: HLS when ready, otherwise the raw file.
  String get playbackUrl {
    final hls = hlsUrl;
    return hls.isNotEmpty ? hls : mediaUrl;
  }

  String get thumbnailUrl => resolveFeedMediaUrl(thumbnail);

  factory StoryItem.fromJson(Map<String, dynamic> json) {
    return StoryItem(
      id: json['id']?.toString() ?? '',
      mediaType: json['media_type']?.toString() ?? 'image',
      file: json['file']?.toString(),
      hlsFile: json['hls_file']?.toString(),
      thumbnail: json['thumbnail']?.toString(),
      caption: json['caption']?.toString(),
      backgroundColor: json['background_color']?.toString(),
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 5,
      closeFriendsOnly: json['close_friends_only'] == true,
      viewsCount: (json['views_count'] as num?)?.toInt() ?? 0,
      reactionsCount: (json['reactions_count'] as num?)?.toInt() ?? 0,
      isViewed: json['is_viewed'] == true,
      currentUserReaction: json['current_user_reaction']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      expiresAt: DateTime.tryParse(json['expires_at']?.toString() ?? ''),
    );
  }

  StoryItem copyWith({
    bool? isViewed,
    int? viewsCount,
    int? reactionsCount,
    String? currentUserReaction,
    bool clearReaction = false,
  }) {
    return StoryItem(
      id: id,
      mediaType: mediaType,
      file: file,
      hlsFile: hlsFile,
      thumbnail: thumbnail,
      caption: caption,
      backgroundColor: backgroundColor,
      durationSeconds: durationSeconds,
      closeFriendsOnly: closeFriendsOnly,
      viewsCount: viewsCount ?? this.viewsCount,
      reactionsCount: reactionsCount ?? this.reactionsCount,
      isViewed: isViewed ?? this.isViewed,
      currentUserReaction:
          clearReaction ? null : (currentUserReaction ?? this.currentUserReaction),
      createdAt: createdAt,
      expiresAt: expiresAt,
    );
  }
}

class StoryTrayItem {
  const StoryTrayItem({
    required this.authorId,
    required this.username,
    required this.avatar,
    this.isMine = false,
    this.allViewed = false,
    this.latestCreatedAt,
    this.stories = const [],
  });

  final String authorId;
  final String username;
  final String avatar;
  final bool isMine;
  final bool allViewed;
  final DateTime? latestCreatedAt;
  final List<StoryItem> stories;

  factory StoryTrayItem.fromJson(Map<String, dynamic> json) {
    final rawStories = json['stories'];
    return StoryTrayItem(
      authorId: json['author_id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      avatar: json['avatar']?.toString() ?? '',
      isMine: json['is_mine'] == true,
      allViewed: json['all_viewed'] == true,
      latestCreatedAt:
          DateTime.tryParse(json['latest_created_at']?.toString() ?? ''),
      stories: rawStories is List
          ? rawStories
              .whereType<Map>()
              .map((e) => StoryItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class StoryViewer {
  const StoryViewer({
    required this.viewerId,
    required this.username,
    this.avatar,
    this.reactionType,
    this.viewedAt,
  });

  final String viewerId;
  final String username;
  final String? avatar;
  final String? reactionType;
  final DateTime? viewedAt;

  factory StoryViewer.fromJson(Map<String, dynamic> json) {
    return StoryViewer(
      viewerId: json['viewer_id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      avatar: json['avatar']?.toString(),
      reactionType: json['reaction_type']?.toString(),
      viewedAt: DateTime.tryParse(json['viewed_at']?.toString() ?? ''),
    );
  }
}
