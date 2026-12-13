import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';

import 'package:innovator/core/config/api_config.dart';
import 'package:innovator/core/network/dio_client.dart';
import 'package:innovator/models/api_response.dart';
import 'package:innovator/innovator/data/models/story_models.dart';

/// Stories — http://36.253.137.34:8012/api/stories (feed service).
class StoryApi {
  StoryApi({DioClient? client}) : _client = client ?? DioClient.shared;

  final DioClient _client;

  /// The tray: own + followed authors' non-expired stories, grouped by author.
  Future<List<StoryTrayItem>> getTray() async {
    final envelope = await _client.get<List<StoryTrayItem>>(
      ApiConfig.feedBaseUrl,
      '/api/stories',
      parse: (raw) => (raw as List? ?? const [])
          .whereType<Map>()
          .map((e) => StoryTrayItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
    return envelope.data ?? const [];
  }

  /// All non-expired stories of one author.
  Future<List<StoryItem>> getUserStories(String authorId) async {
    final envelope = await _client.get<List<StoryItem>>(
      ApiConfig.feedBaseUrl,
      '/api/stories/user/$authorId',
      parse: (raw) => (raw as List? ?? const [])
          .whereType<Map>()
          .map((e) => StoryItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
    return envelope.data ?? const [];
  }

  /// Create a story. Pass media bytes for image/video, or caption-only for text.
  Future<StoryItem> createStory({
    Uint8List? bytes,
    String? filename,
    String? caption,
    String? backgroundColor,
    bool closeFriendsOnly = false,
    int durationSeconds = 5,
  }) async {
    final formData = FormData();
    if (caption != null && caption.isNotEmpty) {
      formData.fields.add(MapEntry('caption', caption));
    }
    if (backgroundColor != null && backgroundColor.isNotEmpty) {
      formData.fields.add(MapEntry('backgroundColor', backgroundColor));
    }
    formData.fields.add(MapEntry('closeFriendsOnly', '$closeFriendsOnly'));
    formData.fields.add(MapEntry('durationSeconds', '$durationSeconds'));

    if (bytes != null && filename != null) {
      final type = _contentType(filename);
      formData.files.add(MapEntry(
        'media',
        MultipartFile.fromBytes(bytes, filename: filename, contentType: type),
      ));
    }

    final envelope = await _client.upload<StoryItem>(
      ApiConfig.feedBaseUrl,
      '/api/stories',
      formData: formData,
      parse: (raw) => StoryItem.fromJson(
        Map<String, dynamic>.from(raw as Map? ?? const {}),
      ),
    );
    final data = envelope.data;
    if (data == null) {
      throw ApiException(envelope.message ?? 'Could not create story');
    }
    return data;
  }

  /// Mark a story as seen (idempotent).
  Future<void> recordView(String storyId) async {
    await _client.post<Object?>(
      ApiConfig.feedBaseUrl,
      '/api/stories/$storyId/view',
      parse: (_) => null,
    );
  }

  /// React to a story (sending the same type again toggles it off).
  /// Returns the new reaction type, or null when toggled off.
  Future<String?> react(String storyId, String type) async {
    final envelope = await _client.post<String?>(
      ApiConfig.feedBaseUrl,
      '/api/stories/$storyId/react',
      body: {'type': type},
      parse: (raw) {
        if (raw is Map) return raw['reaction']?.toString();
        return null;
      },
    );
    return envelope.data;
  }

  /// The author's viewer list (with each viewer's reaction).
  Future<List<StoryViewer>> getViewers(String storyId) async {
    final envelope = await _client.get<List<StoryViewer>>(
      ApiConfig.feedBaseUrl,
      '/api/stories/$storyId/viewers',
      parse: (raw) => (raw as List? ?? const [])
          .whereType<Map>()
          .map((e) => StoryViewer.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
    return envelope.data ?? const [];
  }

  Future<void> deleteStory(String storyId) async {
    await _client.delete<Object?>(
      ApiConfig.feedBaseUrl,
      '/api/stories/$storyId',
      parse: (_) => null,
    );
  }

  MediaType _contentType(String filename) {
    final f = filename.toLowerCase();
    if (f.endsWith('.mp4')) return MediaType('video', 'mp4');
    if (f.endsWith('.mov')) return MediaType('video', 'quicktime');
    if (f.endsWith('.webm')) return MediaType('video', 'webm');
    if (f.endsWith('.png')) return MediaType('image', 'png');
    if (f.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }
}
