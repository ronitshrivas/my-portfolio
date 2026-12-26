import 'package:innovator/core/config/api_config.dart';
import 'package:innovator/core/network/dio_client.dart';
import 'package:innovator/innovator/data/models/event_models.dart';

/// Events service — http://36.253.137.34:8018/api/events.
class EventsApi {
  EventsApi({DioClient? client}) : _client = client ?? DioClient.shared;

  final DioClient _client;

  List<EventDto> _parseList(Object? raw) => (raw as List? ?? const [])
      .whereType<Map>()
      .map((e) => EventDto.fromJson(Map<String, dynamic>.from(e)))
      .toList();

  EventDto? _parseOne(Object? raw) =>
      raw is Map ? EventDto.fromJson(Map<String, dynamic>.from(raw)) : null;

  /// filter: all | upcoming | past | mine | going.
  Future<List<EventDto>> getEvents({String filter = 'all'}) async {
    final envelope = await _client.get<List<EventDto>>(
      ApiConfig.eventsBaseUrl,
      '/api/events',
      query: {'filter': filter},
      parse: _parseList,
    );
    return envelope.data ?? const [];
  }

  Future<EventDto?> getEvent(String id) async {
    final envelope = await _client.get<EventDto?>(
      ApiConfig.eventsBaseUrl,
      '/api/events/$id',
      parse: _parseOne,
    );
    return envelope.data;
  }

  Future<List<EventParticipantDto>> getParticipants(
    String id, {
    String? status,
  }) async {
    final envelope = await _client.get<List<EventParticipantDto>>(
      ApiConfig.eventsBaseUrl,
      '/api/events/$id/participants',
      query: status != null ? {'status': status} : null,
      parse: (raw) => (raw as List? ?? const [])
          .whereType<Map>()
          .map((e) => EventParticipantDto.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
    return envelope.data ?? const [];
  }

  Future<EventDto?> createEvent({
    required String title,
    String description = '',
    String location = '',
    String? dateIso,
    String? endDateIso,
    String category = '',
    String? coverImage,
    bool isOnline = false,
    String? onlineUrl,
  }) async {
    final envelope = await _client.post<EventDto?>(
      ApiConfig.eventsBaseUrl,
      '/api/events',
      body: {
        'title': title,
        'description': description,
        'location': location,
        'date': dateIso ?? '',
        'end_date': endDateIso,
        'category': category,
        'cover_image': coverImage,
        'is_online': isOnline,
        'online_url': onlineUrl,
      },
      parse: _parseOne,
    );
    return envelope.data;
  }

  Future<EventDto?> updateEvent(
    String id,
    Map<String, dynamic> changes,
  ) async {
    final envelope = await _client.put<EventDto?>(
      ApiConfig.eventsBaseUrl,
      '/api/events/$id',
      body: changes,
      parse: _parseOne,
    );
    return envelope.data;
  }

  Future<void> deleteEvent(String id) async {
    await _client.delete<Object?>(
      ApiConfig.eventsBaseUrl,
      '/api/events/$id',
      parse: (_) => null,
    );
  }

  /// RSVP with a status: 'going' or 'interested'. Returns the updated event.
  Future<EventDto?> rsvp(String id, {String status = 'going'}) async {
    final envelope = await _client.post<EventDto?>(
      ApiConfig.eventsBaseUrl,
      '/api/events/$id/rsvp',
      body: {'status': status},
      parse: _parseOne,
    );
    return envelope.data;
  }

  /// Removes the current user's RSVP. Returns the updated event.
  Future<EventDto?> cancelRsvp(String id) async {
    final envelope = await _client.delete<EventDto?>(
      ApiConfig.eventsBaseUrl,
      '/api/events/$id/rsvp',
      parse: _parseOne,
    );
    return envelope.data;
  }
}
