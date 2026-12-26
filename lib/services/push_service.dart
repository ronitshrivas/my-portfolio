import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:innovator/innovator/data/sources/fcm_token_api.dart';
import 'package:innovator/services/auth_session.dart';

/// Base URL of the chat service. Kept as a bare constant (not ApiConfig) so the
/// background notification-action isolate can use it without importing the app's
/// config graph. Must match ApiConfig.chatBaseUrl.
const String _kChatBaseUrl = 'http://36.253.137.34:8014';

/// SharedPreferences key the app stores the access token under (see AuthSession).
const String _kAccessTokenKey = 'auth_access_token';

/// Notification action ids.
const String _kReplyActionId = 'INNOVATOR_REPLY';
const String _kMarkReadActionId = 'INNOVATOR_MARK_READ';

/// Key of the text the user types into the Reply action's input box.
const String _kReplyInputKey = 'reply_text';

/// Background isolate handler for incoming FCM messages. Must be a top-level
/// function annotated with `vm:entry-point` so it survives tree-shaking and runs
/// when the app is dead.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // The backend sends data-only messages, so the system tray no longer shows
  // anything on its own — this isolate must render the notification itself.
  await PushService.instance.showFromMessage(message);
}

/// Background isolate handler for notification ACTION taps (Reply / Mark-as-read)
/// when the app is not in the foreground. Runs in its own isolate with no access
/// to app singletons, so it does everything self-contained: reads the token from
/// SharedPreferences and calls the chat API directly over http.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  await PushService.handleActionResponse(response);
}

/// End-to-end push notifications: FCM registration, foreground display through
/// flutter_local_notifications, chat-style MessagingStyle with the sender's
/// avatar, inline Reply + Mark-as-read actions, and tap deep-linking.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  /// Set from main() so taps can navigate from anywhere.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  final _messaging = FirebaseMessaging.instance;
  final _local = FlutterLocalNotificationsPlugin();
  final _tokenApi = FcmTokenApi();

  // Must match the manifest's
  // com.google.firebase.messaging.default_notification_channel_id so
  // foreground (local) and background (system tray) notifications share one
  // high-importance channel.
  static const _channelId = 'high_importance_channel';
  static const _channelName = 'High Importance Notifications';
  // Base key for the Feed token-record id. It is namespaced per account
  // (see [_feedTokenKey]) so switching accounts never deletes another
  // account's server-side push registration.
  static const _kFeedTokenIdBase = 'fcm_feed_token_id';

  /// Per-account key for the stored Feed token-record id. Falls back to the
  /// legacy un-namespaced key when there is no active user (shouldn't happen
  /// after login, but keeps reads safe).
  String _feedTokenKey() {
    final uid = AuthSession.instance.userId;
    return (uid == null || uid.isEmpty)
        ? _kFeedTokenIdBase
        : '${_kFeedTokenIdBase}_$uid';
  }

  bool _localReady = false;

  /// Routes a tapped notification using its FCM data map. Assigned by the app
  /// shell (dashboard) so deep-links land on the right screen.
  void Function(Map<String, dynamic> data)? onDeepLink;

  /// Fires whenever a push arrives while the app is in the foreground. The shell
  /// uses this to refresh badges (chat / notifications) live.
  void Function(Map<String, dynamic> data)? onForegroundMessage;

  /// One-time local-notifications setup — call from main() before runApp.
  Future<void> initLocalNotifications() async {
    if (_localReady) return;
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _local.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: _onForegroundResponse,
      // Reply / Mark-as-read taps while the app is backgrounded or killed land
      // in this top-level handler, running in a dedicated isolate.
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    final androidPlugin =
        _local.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    // Android 13+: the local-notifications plugin needs the POST_NOTIFICATIONS
    // runtime permission granted, otherwise show() silently does nothing.
    final granted = await androidPlugin?.requestNotificationsPermission();
    debugPrint('[Push] POST_NOTIFICATIONS granted=$granted');

    // Recreate the channel at MAX importance. Android caches channel settings,
    // so if it was ever created at a lower importance the heads-up pop-up won't
    // appear — deleting first forces the new importance to take effect.
    await androidPlugin?.deleteNotificationChannel(_channelId);
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Likes, comments, follows and messages',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
      ),
    );
    _localReady = true;
  }

  /// Foreground tap/action handler. Chat actions (reply / mark-read) are handled
  /// the same way as in the background so behaviour is identical whether the app
  /// is open or not; a plain body tap deep-links.
  void _onForegroundResponse(NotificationResponse response) {
    if (response.actionId == _kReplyActionId ||
        response.actionId == _kMarkReadActionId) {
      // Fire and forget; don't block the UI thread on the network call.
      handleActionResponse(response);
      return;
    }
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    try {
      final data = Map<String, dynamic>.from(jsonDecode(payload) as Map);
      instance.handleTap(data);
    } catch (_) {}
  }

  bool _listenersAttached = false;

  /// Attaches the foreground-message + tap listeners exactly once. Safe to call
  /// from main() at launch, before login, so foreground pushes always show.
  void attachForegroundListener() {
    if (_listenersAttached) return;
    _listenersAttached = true;
    debugPrint('[Push] foreground listener attached');
    FirebaseMessaging.onMessage.listen(_showForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => handleTap(m.data));
  }

  bool _permissionsRequested = false;

  /// Prompts for notification permission (FCM + local plugin) exactly once, and
  /// enables foreground presentation. Safe to call at launch before login.
  Future<void> ensurePermissions() async {
    if (_permissionsRequested) return;
    _permissionsRequested = true;
    final settings =
        await _messaging.requestPermission(alert: true, badge: true, sound: true);
    debugPrint('[Push] FCM authorizationStatus=${settings.authorizationStatus}');
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  /// Requests permission, gets the FCM token, registers it, and wires the
  /// tap-from-cold-start handler. Call after a successful login.
  Future<void> init() async {
    await initLocalNotifications();
    attachForegroundListener();
    await ensurePermissions();

    // getToken can throw SERVICE_NOT_AVAILABLE when Play Services / the network
    // is briefly unreachable. Don't let that abort init — retry a few times with
    // backoff, and rely on onTokenRefresh to catch up if it never succeeds now.
    await _fetchAndRegisterToken();

    _messaging.onTokenRefresh.listen((newToken) {
      _registerToken(newToken);
    });

    // App launched from a terminated state by tapping a notification.
    final initial = await _messaging.getInitialMessage();
    if (initial != null) {
      handleTap(initial.data);
    }
  }

  /// Fetches the FCM token with retries. Survives transient
  /// SERVICE_NOT_AVAILABLE errors so push setup doesn't abort.
  Future<void> _fetchAndRegisterToken() async {
    for (var attempt = 1; attempt <= 4; attempt++) {
      try {
        final token = await _messaging.getToken();
        if (token != null && token.isNotEmpty) {
          debugPrint('[Push] FCM token acquired (attempt $attempt)');
          await _registerToken(token);
          return;
        }
      } catch (e) {
        debugPrint('[Push] getToken attempt $attempt failed: $e');
      }
      await Future<void>.delayed(Duration(seconds: attempt * 3));
    }
    debugPrint('[Push] getToken gave up; onTokenRefresh will retry later');
  }

  Future<void> _registerToken(String token) async {
    final deviceName = _deviceName();
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _feedTokenKey();
      final existingId = prefs.getString(key);
      if (existingId != null && existingId.isNotEmpty) {
        await _tokenApi.updateFeed(
          tokenId: existingId,
          token: token,
          deviceName: deviceName,
        );
      } else {
        final id = await _tokenApi.registerFeed(
          token: token,
          deviceName: deviceName,
        );
        if (id != null && id.isNotEmpty) {
          await prefs.setString(key, id);
        }
      }
    } catch (_) {
      // Registration is best-effort; a refresh or next login retries.
    }
    try {
      await _tokenApi.registerEcommerce(token: token);
    } catch (_) {}
  }

  /// Deletes the stored token record — call on logout.
  Future<void> unregister() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _feedTokenKey();
      final id = prefs.getString(key);
      if (id != null && id.isNotEmpty) {
        await _tokenApi.deleteFeed(id);
      }
      await prefs.remove(key);
      await _messaging.deleteToken();
    } catch (_) {}
  }

  /// Registers push for the account that just became active, WITHOUT
  /// deleting the device-level FCM token (other stored accounts still need
  /// it). The server keeps one token record per (account, device); this
  /// upserts the now-active account's record under its own namespaced key.
  Future<void> registerForActiveAccount() async {
    if (!AuthSession.instance.isSignedIn) return;
    await _fetchAndRegisterToken();
  }

  Future<void> _showForeground(RemoteMessage message) async {
    debugPrint('[Push] onMessage fired — data=${message.data}');
    await showFromMessage(message);
  }

  /// Renders a heads-up notification from an FCM message. Works from both the
  /// foreground listener and the background isolate, since the backend now
  /// sends data-only payloads that never auto-display in the tray.
  Future<void> showFromMessage(RemoteMessage message) async {
    // Make sure the channel exists even if init() hasn't run yet in this
    // isolate, so the notification always has a place to land.
    await initLocalNotifications();

    // Let the shell refresh its badges live (chat / notifications).
    onForegroundMessage?.call(message.data);

    final notification = message.notification;
    final data = message.data;
    final title = notification?.title ??
        (data['title']?.toString().trim().isNotEmpty == true
            ? data['title'].toString().trim()
            : (data['sender_username']?.toString().trim().isNotEmpty == true
                ? data['sender_username'].toString().trim()
                : 'Innovator'));
    final body = notification?.body ??
        (data['body']?.toString().trim().isNotEmpty == true
            ? data['body'].toString().trim()
            : (data['message']?.toString().trim().isNotEmpty == true
                ? data['message'].toString().trim()
                : 'You have a new notification'));

    await showLocal(title: title, body: body, data: data);
  }

  /// Shows a heads-up local notification. Reused by the FCM foreground path and
  /// the notification poller. [id] lets callers avoid duplicate notifications
  /// (e.g. the same server notification id); defaults to a time-based id.
  ///
  /// Message-type pushes get the richer chat treatment: the sender's avatar as
  /// the large icon, a MessagingStyle layout, and Reply + Mark-as-read actions.
  Future<void> showLocal({
    required String title,
    required String body,
    Map<String, dynamic> data = const {},
    int? id,
  }) async {
    await initLocalNotifications();
    final notifId = id ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final isMessage = data['type']?.toString() == 'message';
    debugPrint('[Push] showing local notification — title="$title" body="$body"'
        ' (message=$isMessage)');

    try {
      // Fetch the sender's avatar (if any) as a local file so Android can draw
      // it as the large icon / MessagingStyle person icon. A URL can't be used
      // directly; failure just falls back to the app icon.
      final avatarUrl = data['sender_avatar']?.toString();
      final avatarPath = await _downloadAvatar(avatarUrl);

      final androidDetails = isMessage
          ? _buildMessageAndroidDetails(title, body, avatarPath)
          : AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: 'Likes, comments, follows and messages',
              importance: Importance.max,
              priority: Priority.high,
              // Bare resource name — flutter_local_notifications resolves this
              // against res/; the '@mipmap/' prefix makes show() fail silently.
              icon: 'ic_launcher',
              ticker: title,
              visibility: NotificationVisibility.public,
              largeIcon: avatarPath != null
                  ? FilePathAndroidBitmap(avatarPath)
                  : null,
              styleInformation:
                  BigTextStyleInformation(body, contentTitle: title),
            );

      await _local.show(
        notifId,
        title,
        body,
        NotificationDetails(
          android: androidDetails,
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(data),
      );
      debugPrint('[Push] _local.show() completed');
    } catch (e, st) {
      debugPrint('[Push] _local.show() FAILED: $e\n$st');
    }
  }

  /// Builds a chat-style Android notification for a message: MessagingStyle with
  /// the sender as a Person (shows their avatar), plus a Reply input box and a
  /// Mark-as-read button.
  AndroidNotificationDetails _buildMessageAndroidDetails(
    String title,
    String body,
    String? avatarPath,
  ) {
    final person = Person(
      name: title, // sender's display name
      key: title,
      icon: avatarPath != null ? BitmapFilePathAndroidIcon(avatarPath) : null,
    );

    final messagingStyle = MessagingStyleInformation(
      person, // "me" / conversation owner; name shown is the sender's
      conversationTitle: title,
      groupConversation: false,
      messages: [
        Message(body, DateTime.now(), person),
      ],
    );

    return AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Likes, comments, follows and messages',
      importance: Importance.max,
      priority: Priority.high,
      icon: 'ic_launcher',
      ticker: title,
      category: AndroidNotificationCategory.message,
      visibility: NotificationVisibility.public,
      largeIcon:
          avatarPath != null ? FilePathAndroidBitmap(avatarPath) : null,
      styleInformation: messagingStyle,
      actions: <AndroidNotificationAction>[
        const AndroidNotificationAction(
          _kReplyActionId,
          'Reply',
          // allowGeneratedReplies lets Android suggest smart replies too.
          allowGeneratedReplies: true,
          inputs: <AndroidNotificationActionInput>[
            AndroidNotificationActionInput(
              label: 'Message',
            ),
          ],
          // Keep the notification around while the reply is sent in background.
          showsUserInterface: false,
          cancelNotification: false,
        ),
        const AndroidNotificationAction(
          _kMarkReadActionId,
          'Mark as read',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    );
  }

  /// Downloads [url] to a temp file and returns its path, or null on any failure
  /// or when there is no URL. Safe to call from the background isolate.
  Future<String?> _downloadAvatar(String? url) async {
    if (url == null || url.trim().isEmpty) return null;
    if (!url.startsWith('http')) return null;
    try {
      final resp = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) return null;

      final dir = await getTemporaryDirectory();
      // Stable file name per URL so we don't fill the temp dir with copies.
      final name = 'notif_avatar_${url.hashCode}.img';
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(resp.bodyBytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Handles a Reply / Mark-as-read action tap. Self-contained so it works in
  /// the background isolate: reads the access token from SharedPreferences and
  /// the conversation id from the payload, then calls the chat API over http.
  static Future<void> handleActionResponse(NotificationResponse response) async {
    try {
      final payload = response.payload;
      if (payload == null || payload.isEmpty) return;
      final data = Map<String, dynamic>.from(jsonDecode(payload) as Map);

      // Message pushes carry the conversation id in related_post_id.
      final conversationId = data['related_post_id']?.toString();
      if (conversationId == null || conversationId.isEmpty) return;

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_kAccessTokenKey);
      if (token == null || token.isEmpty) return; // not signed in

      if (response.actionId == _kReplyActionId) {
        final text = response.input?.trim();
        if (text == null || text.isEmpty) return;
        await _sendReply(conversationId, text, token);
      } else if (response.actionId == _kMarkReadActionId) {
        await _markRead(conversationId, token);
      }
    } catch (e) {
      debugPrint('[Push] action handler failed: $e');
    }
  }

  /// POST /api/chat/conversations/{id}/messages — sends a reply typed into the
  /// notification's input box.
  static Future<void> _sendReply(
    String conversationId,
    String text,
    String token,
  ) async {
    try {
      final uri = Uri.parse(
          '$_kChatBaseUrl/api/chat/conversations/$conversationId/messages');
      final resp = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'content': text,
              'message_type': 'text',
            }),
          )
          .timeout(const Duration(seconds: 15));
      debugPrint('[Push] reply sent — status=${resp.statusCode}');
    } catch (e) {
      debugPrint('[Push] reply send failed: $e');
    }
  }

  /// POST /api/chat/conversations/{id}/read — marks the conversation read.
  static Future<void> _markRead(String conversationId, String token) async {
    try {
      final uri = Uri.parse(
          '$_kChatBaseUrl/api/chat/conversations/$conversationId/read');
      final resp = await http.post(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 15));
      debugPrint('[Push] mark-read — status=${resp.statusCode}');
    } catch (e) {
      debugPrint('[Push] mark-read failed: $e');
    }
  }

  /// Central deep-link router. Reads type + related_post_id from the FCM data
  /// and hands off to the app shell via [onDeepLink].
  void handleTap(Map<String, dynamic> data) {
    if (data.isEmpty) return;
    final normalized = data.map((k, v) => MapEntry(k, v));
    final link = onDeepLink;
    if (link != null) {
      link(normalized);
    } else {
      // Route registered later — stash it so the shell can consume it on start.
      _pending = normalized;
    }
  }

  Map<String, dynamic>? _pending;

  /// Consumed by the app shell once it has registered [onDeepLink].
  Map<String, dynamic>? takePendingDeepLink() {
    final p = _pending;
    _pending = null;
    return p;
  }

  String _deviceName() {
    if (Platform.isAndroid) return 'Android';
    if (Platform.isIOS) return 'iOS';
    return defaultTargetPlatform.name;
  }
}
