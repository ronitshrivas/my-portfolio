import 'package:innovator/core/config/api_config.dart';

/// Resolves an event cover / avatar URL served by the events service (8018),
/// or an external absolute URL, onto something loadable. Relative paths are
/// prefixed with the events host.
String? resolveEventMediaUrl(String? path) {
  final raw = path?.trim();
  if (raw == null || raw.isEmpty) return null;
  if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
  return '${ApiConfig.eventsBaseUrl}${raw.startsWith('/') ? '' : '/'}$raw';
}

class EventParticipantDto {
  const EventParticipantDto({
    required this.userId,
    this.username,
    this.avatar,
    this.status = 'going',
    this.createdAt,
  });

  final String userId;
  final String? username;
  final String? avatar;
  final String status;
  final DateTime? createdAt;

  factory EventParticipantDto.fromJson(Map<String, dynamic> json) {
    return EventParticipantDto(
      userId: json['user_id']?.toString() ?? '',
      username: json['username'] as String?,
      avatar: resolveEventMediaUrl(json['avatar']?.toString()),
      status: (json['status'] as String?)?.trim().isNotEmpty == true
          ? json['status'] as String
          : 'going',
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

class EventDto {
  const EventDto({
    required this.id,
    required this.title,
    this.description = '',
    this.location = '',
    this.date,
    this.endDate,
    this.category = '',
    this.coverImage,
    this.isOnline = false,
    this.onlineUrl,
    this.createdBy,
    this.createdByUsername,
    this.createdByAvatar,
    this.isHost = false,
    this.participantsCount = 0,
    this.interestedCount = 0,
    this.isParticipant = false,
    this.myRsvp,
    this.createdAt,
  });

  final String id;
  final String title;
  final String description;
  final String location;
  final DateTime? date;
  final DateTime? endDate;
  final String category;
  final String? coverImage;
  final bool isOnline;
  final String? onlineUrl;
  final String? createdBy;
  final String? createdByUsername;
  final String? createdByAvatar;
  final bool isHost;
  final int participantsCount;
  final int interestedCount;
  final bool isParticipant;

  /// The current user's RSVP: 'going', 'interested', or null.
  final String? myRsvp;
  final DateTime? createdAt;

  bool get isGoing => myRsvp == 'going';
  bool get isInterested => myRsvp == 'interested';
  bool get isPast => date != null && date!.toUtc().isBefore(DateTime.now().toUtc());

  factory EventDto.fromJson(Map<String, dynamic> json) {
    DateTime? parse(Object? v) =>
        v is String ? DateTime.tryParse(v) : null;
    return EventDto(
      id: json['id']?.toString() ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      location: json['location'] as String? ?? '',
      date: parse(json['date']),
      endDate: parse(json['end_date']),
      category: json['category'] as String? ?? '',
      coverImage: resolveEventMediaUrl(json['cover_image']?.toString()),
      isOnline: json['is_online'] == true,
      onlineUrl: json['online_url'] as String?,
      createdBy: json['created_by']?.toString(),
      createdByUsername: json['created_by_username'] as String?,
      createdByAvatar: resolveEventMediaUrl(json['created_by_avatar']?.toString()),
      isHost: json['is_host'] == true,
      participantsCount: (json['participants_count'] as num?)?.toInt() ?? 0,
      interestedCount: (json['interested_count'] as num?)?.toInt() ?? 0,
      isParticipant: json['is_participant'] == true,
      myRsvp: (json['my_rsvp'] as String?)?.trim().isNotEmpty == true
          ? json['my_rsvp'] as String
          : null,
      createdAt: parse(json['created_at']),
    );
  }

  EventDto copyWith({
    String? myRsvp,
    bool clearRsvp = false,
    int? participantsCount,
    int? interestedCount,
    bool? isParticipant,
  }) {
    return EventDto(
      id: id,
      title: title,
      description: description,
      location: location,
      date: date,
      endDate: endDate,
      category: category,
      coverImage: coverImage,
      isOnline: isOnline,
      onlineUrl: onlineUrl,
      createdBy: createdBy,
      createdByUsername: createdByUsername,
      createdByAvatar: createdByAvatar,
      isHost: isHost,
      participantsCount: participantsCount ?? this.participantsCount,
      interestedCount: interestedCount ?? this.interestedCount,
      isParticipant: isParticipant ?? this.isParticipant,
      myRsvp: clearRsvp ? null : (myRsvp ?? this.myRsvp),
      createdAt: createdAt,
    );
  }
}
