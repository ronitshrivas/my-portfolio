import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:innovator/core/cache/hive_cache.dart';
import 'package:innovator/innovator/providers/innovator_providers.dart';
import 'package:innovator/services/auth_session.dart';
import 'package:innovator/services/chat_socket.dart';
import 'package:innovator/services/feed_cache.dart';
import 'package:innovator/services/memory_cache.dart';
import 'package:innovator/services/notification_poller.dart';
import 'package:innovator/services/push_service.dart';

/// Coordinates everything that must happen when the active account changes, so
/// the rest of the app (DioClient, feed, profile, chat, notifications, push)
/// switches over cleanly in one call.
///
/// The actual persisted state lives in [AuthSession]; this service only wires
/// the side effects (cache clearing, provider invalidation, realtime restart,
/// per-account push registration).
class AccountSwitchService {
  AccountSwitchService._();
  static final AccountSwitchService instance = AccountSwitchService._();

  /// Switches the active account to [userId] and refetches everything as that
  /// user. No-op (returns false) when [userId] is already active or unknown.
  ///
  /// Call with the dashboard's [ref] so the feed/profile/notification providers
  /// rebuild. Safe to await; UI should show a brief spinner while it runs.
  Future<bool> switchTo(WidgetRef ref, String userId) async {
    if (userId == AuthSession.instance.activeUserId) return false;

    final ok = await AuthSession.instance.switchTo(userId);
    if (!ok) return false;

    await _resetRuntimeForNewActiveAccount(ref);
    return true;
  }

  /// Removes [userId]. If it was the active account, the next account becomes
  /// active and the runtime is reset for it. Returns the new active user id, or
  /// null when no accounts remain (caller should route to login).
  Future<String?> removeAccount(WidgetRef ref, String userId) async {
    final wasActive = userId == AuthSession.instance.activeUserId;

    // Best-effort: detach the removed account's server-side push record. We can
    // only reach it while it is the active account (its token is what the
    // Bearer carries), so detach first if it is active.
    if (wasActive) {
      try {
        await PushService.instance.unregister();
      } catch (_) {}
    }

    final newActive = await AuthSession.instance.removeAccount(userId);

    if (wasActive) {
      if (newActive == null) {
        // No accounts left — tear down realtime; caller routes to login.
        ChatSocket.instance.dispose();
        NotificationPoller.instance.reset();
        MemoryCache.clear();
        FeedCache.invalidate();
        return null;
      }
      await _resetRuntimeForNewActiveAccount(ref);
    }
    return newActive;
  }

  /// Public entry used after the add-account login flow: the new account is
  /// already active in [AuthSession], so this just resets the runtime to it.
  Future<void> refreshForActiveAccount(WidgetRef ref) =>
      _resetRuntimeForNewActiveAccount(ref);

  /// Clears every per-user cache, rebuilds the user-scoped providers, restarts
  /// realtime, and registers push for whoever is now active.
  Future<void> _resetRuntimeForNewActiveAccount(WidgetRef ref) async {
    // 1) Drop caches keyed to the previous user.
    MemoryCache.clear();
    FeedCache.invalidate();
    try {
      final HiveCache? cache = ref.read(innovatorCacheProvider).valueOrNull;
      await cache?.clear();
    } catch (_) {}

    // 2) Tear down realtime bound to the old token.
    ChatSocket.instance.dispose();
    NotificationPoller.instance.reset();

    // 3) Rebuild user-scoped providers. currentUserProvider + feedController
    //    re-hydrate from the (now-cleared) Hive cache, so they start empty and
    //    refetch for the new user. Family providers are invalidated wholesale.
    ref.invalidate(currentUserProvider);
    ref.invalidate(feedControllerProvider);
    ref.invalidate(myProfileProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(userProfileProvider);
    ref.invalidate(userPostsProvider);
    ref.invalidate(suggestedUsersProvider);
    ref.invalidate(findFriendsProvider);
    ref.invalidate(verificationStatusProvider);
    ref.invalidate(chatUnreadCountProvider);

    // 4) Restart realtime on the new token and register push for this account.
    ChatSocket.instance.connect();
    NotificationPoller.instance.start();
    try {
      await PushService.instance.registerForActiveAccount();
    } catch (e) {
      debugPrint('[AccountSwitch] push re-register failed: $e');
    }
  }
}
