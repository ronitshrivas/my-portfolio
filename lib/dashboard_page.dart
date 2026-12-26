import 'dart:async';

import 'package:flutter/material.dart';
import 'theme/brand_colors.dart';
import 'package:flutter/services.dart';

import 'package:innovator/KMS/core/constants/service/auth_wrapper.dart';
import 'package:innovator/ecommerce/presentation/pages/cart_page.dart';
import 'chat_page.dart';
import 'find_friends_page.dart';
import 'get_verification_page.dart';
import 'services/chat_socket.dart';
import 'services/app_update_service.dart';
import 'services/notification_poller.dart';
import 'package:innovator/elearning/presentation/pages/elearning_page.dart';
import 'login_page.dart';
import 'notifications_page.dart';
import 'widgets/reels_page.dart';
import 'widgets/events_page.dart';
import 'post_page.dart';
import 'privacy_policy_page.dart';
import 'settings_page.dart';
import 'profile_page.dart';
import 'search_section.dart';
import 'package:innovator/core/config/api_config.dart';
import 'package:innovator/innovator/data/sources/auth_api.dart';
import 'package:innovator/innovator/data/sources/profile_api.dart';
import 'account/follow_requests_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:innovator/innovator/data/sources/feed_api.dart';
import 'package:innovator/innovator/providers/innovator_providers.dart';
import 'services/auth_session.dart';
import 'services/pending_post.dart';
import 'services/push_service.dart';
import 'package:innovator/ecommerce/presentation/pages/shop_page.dart';
import 'widgets/animated_blob_background.dart';
import 'widgets/glass_drawer.dart';
import 'widgets/account_switcher_sheet.dart';
import 'services/account_switch_service.dart';
import 'widgets/liquid_nav_bar.dart';
import 'widgets/news_feed_section.dart';

const _ink = BrandColors.ink;

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key, required this.email});

  final String email;

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage>
    with WidgetsBindingObserver {
  // Bar layout: Chat, E-learning, Search · [logo] · Post, Shop, Menu.
  static const _navLeading = [
    LiquidNavItem(icon: Icons.chat_bubble_outline_rounded, label: 'Chat'),
    LiquidNavItem(icon: Icons.school_outlined, label: 'E-learning'),
    LiquidNavItem(icon: Icons.search_rounded, label: 'Search'),
  ];
  static const _navTrailing = [
    LiquidNavItem(icon: Icons.post_add_rounded, label: 'Post'),
    LiquidNavItem(icon: Icons.storefront_outlined, label: 'Shop'),
    LiquidNavItem(icon: Icons.menu_rounded, label: 'Menu', pinBottom: true),
  ];
  static const _navItems = [..._navLeading, ..._navTrailing];

  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _scroll = ScrollController();

  NavDock _dock = NavDock.bottom;
  int _selected = -1;
  int _feedGeneration = 0;

  PendingPost? _pendingPost;
  final _feedApiForUpload = FeedApi();
  bool _showCart = false;
  bool _showProfile = false;
  bool _showNotifications = false;
  // True while a chat conversation thread is open — hides the nav bar so the
  // composer sits directly above the keyboard.
  bool _chatThreadActive = false;
  bool _dragging = false;
  Offset _dragPos = Offset.zero;
  NavDock? _previewDock;
  String? _avatarUrl;

  StreamSubscription<Map<String, dynamic>>? _chatBadgeSub;

  /// Message ids already counted toward the badge, to ignore duplicate frames.
  final Set<String> _seenBadgeMessageIds = {};

  @override
  void initState() {
    super.initState();
    _loadAvatar();
    // Route notification taps once the shell is mounted.
    PushService.instance.onDeepLink = _handleNotificationTap;
    // Live-refresh badges when a push arrives while the app is open.
    PushService.instance.onForegroundMessage = _handleForegroundPush;
    final pending = PushService.instance.takePendingDeepLink();
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _handleNotificationTap(pending),
      );
    }
    // Prompt for a Play Store update if a newer version is available.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdateService.instance.checkForUpdate(context);
    });
    // Connect the chat socket at shell startup (not just when the Chat tab
    // opens) so messages arrive — and the badge updates — from any page.
    ChatSocket.instance.connect();
    // Bump the Chat badge when a message arrives and the user isn't already on
    // the Chat tab (where it's read immediately).
    _chatBadgeSub = ChatSocket.instance.messages.listen((data) {
      if (!mounted) return;
      final senderId = (data['SenderId'] ?? data['sender_id'] ?? '').toString();
      if (senderId == AuthSession.instance.userId) return; // ignore own echoes
      if (_selected == _chatIndex) return; // already viewing chat
      // The socket can deliver the same frame twice — dedupe by message id so a
      // single message only bumps the badge once.
      final id = (data['Id'] ?? data['id'] ?? '').toString();
      if (id.isNotEmpty && !_seenBadgeMessageIds.add(id)) return;
      ref.read(chatUnreadCountProvider.notifier).increment();
    });
    // Foreground notification poller: shows heads-up alerts for new
    // notifications even if FCM delivery is dropped by the OS, and refreshes
    // the drawer badge when new items land.
    WidgetsBinding.instance.addObserver(this);
    NotificationPoller.instance.onNewNotifications =
        () => ref.invalidate(notificationsProvider);
    NotificationPoller.instance.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Poll only in the foreground; the OS handles background notifications.
    if (state == AppLifecycleState.resumed) {
      NotificationPoller.instance.start();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      NotificationPoller.instance.stop();
    }
  }

  /// A push arrived while the app is open — refresh the affected badge live.
  void _handleForegroundPush(Map<String, dynamic> data) {
    if (!mounted) return;
    final type = (data['type'] ?? '').toString().toLowerCase();
    if (type == 'message') {
      // Chat badge is bumped by the WebSocket listener; refresh to stay exact.
      if (_selected != _chatIndex) {
        ref.read(chatUnreadCountProvider.notifier).refresh();
      }
    } else {
      // Like / comment / follow / repost / new post → a new notification.
      ref.invalidate(notificationsProvider);
    }
  }

  /// Deep-links a tapped push (foreground, background, or cold-start) using its
  /// FCM data map. Routes to the specific destination for each notification
  /// type: message → chat, follow → follow requests, like/comment/repost/
  /// mention/post → the specific post, and anything else → the notifications
  /// list.
  void _handleNotificationTap(Map<String, dynamic> data) {
    if (!mounted) return;
    final type = (data['type'] ?? '').toString().toLowerCase();
    final postId =
        (data['related_post_id'] ?? data['post_id'] ?? '').toString().trim();

    // Messages open the Chat tab.
    if (type == 'message') {
      setState(() {
        _selected = _chatIndex;
        _showNotifications = false;
        _showProfile = false;
        _showCart = false;
      });
      return;
    }

    // Follows open the follow-requests / connections screen.
    if (type == 'follow') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const FollowRequestsPage()),
      );
      return;
    }

    // Post-related notifications open the exact post.
    const postTypes = {'like', 'comment', 'reply', 'repost', 'mention', 'post'};
    if (postId.isNotEmpty && (postTypes.contains(type) || type.isEmpty)) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => SinglePostPage(postId: postId)),
      );
      return;
    }

    // Fallback: open the notifications list.
    setState(() {
      _showNotifications = true;
      _showProfile = false;
      _showCart = false;
      _selected = -1;
    });
  }

  Future<void> _loadAvatar() async {
    try {
      final me = await ProfileApi().getMe();
      if (!mounted) return;
      setState(() => _avatarUrl = _resolveProfileAvatar(me.avatar));
    } catch (_) {
      // Keep the initial fallback if the profile can't be fetched.
    }
  }

  /// Avatars come from the profile service (8011); prefix relative paths.
  String? _resolveProfileAvatar(String? path) {
    final raw = path?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    return '${ApiConfig.profileBaseUrl}${raw.startsWith('/') ? '' : '/'}$raw';
  }

  @override
  void dispose() {
    if (PushService.instance.onDeepLink == _handleNotificationTap) {
      PushService.instance.onDeepLink = null;
    }
    if (PushService.instance.onForegroundMessage == _handleForegroundPush) {
      PushService.instance.onForegroundMessage = null;
    }
    _chatBadgeSub?.cancel();
    AppUpdateService.instance.dispose();
    WidgetsBinding.instance.removeObserver(this);
    NotificationPoller.instance.stop();
    _scroll.dispose();
    super.dispose();
  }

  void _openSettings() {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder:
            (_, animation, __) => FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              ),
              child: SettingsPage(appVersion: '1.0.0', onLoggedOut: _logout),
            ),
      ),
    );
  }

  /// Opens the account-switcher sheet. Switching is handled inside the
  /// sheet via AccountSwitchService; this only provides the add-account and
  /// last-account-removed callbacks.
  void _openAccountSwitcher() {
    AccountSwitcherSheet.show(
      context,
      onAddAccount: _addAccount,
      onSignedOut: _routeToLogin,
    );
  }

  /// Pushes the login screen in add-account mode. On success the new account
  /// is already active in AuthSession, so we reset the runtime to refetch
  /// feed/profile/notifications and register push for it.
  Future<void> _addAccount() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const LoginPage(addAccountMode: true),
      ),
    );
    if (added == true && mounted) {
      await AccountSwitchService.instance.refreshForActiveAccount(ref);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account added')),
        );
      }
    }
  }

  void _routeToLogin() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, animation, __) =>
            FadeTransition(opacity: animation, child: const LoginPage()),
      ),
    );
  }

  Future<void> _logout() async {
    await AuthApi().logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder:
            (_, animation, __) =>
                FadeTransition(opacity: animation, child: const LoginPage()),
      ),
    );
  }

  /// Receives a composed post from the composer, shows it as "posting…" in the
  /// feed, and uploads it in the background so the app stays usable.
  void _startPendingPost(PendingPost pending) {
    setState(() => _pendingPost = pending);
    _uploadPending(pending);
  }

  Future<void> _uploadPending(PendingPost pending) async {
    try {
      await _feedApiForUpload.createPost(
        content: pending.content,
        categoryIds: pending.categoryIds,
        media: pending.media,
      );
      if (!mounted) return;
      // Done — drop the posting card and refresh the feed so the real post
      // appears from the server.
      setState(() {
        _pendingPost = null;
        _feedGeneration++;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => pending.status = PendingPostStatus.failed);
    }
  }

  void _retryPending() {
    final pending = _pendingPost;
    if (pending == null) return;
    setState(() => pending.status = PendingPostStatus.uploading);
    _uploadPending(pending);
  }

  void _dismissPending() {
    setState(() => _pendingPost = null);
  }

  void _onNavSelect(int index) {
    final item = _navItems[index];
    if (item.label == 'Menu') {
      _scaffoldKey.currentState?.openDrawer();
      return;
    }
    // Leaving the Chat tab: re-sync the unread count so the badge reflects
    // any conversations read while it was open.
    if (_selected == _chatIndex && item.label != 'Chat') {
      ref.read(chatUnreadCountProvider.notifier).refresh();
    }
    setState(() {
      _selected = index;
      _showCart = false;
      _showProfile = false;
      _showNotifications = false;
      // Leaving via the nav bar means we're no longer in a chat thread.
      if (item.label != 'Chat') _chatThreadActive = false;
    });
    if (item.label == 'Chat') {
      ref.read(chatUnreadCountProvider.notifier).refresh();
    }
  }

  int get _shopIndex => _navItems.indexWhere((i) => i.label == 'Shop');
  int get _postIndex => _navItems.indexWhere((i) => i.label == 'Post');
  int get _searchIndex => _navItems.indexWhere((i) => i.label == 'Search');
  int get _learnIndex => _navItems.indexWhere((i) => i.label == 'E-learning');
  int get _chatIndex => _navItems.indexWhere((i) => i.label == 'Chat');

  /// Logo tap: back to the feed, scrolled to the top.
  void _goToFeed() {
    setState(() {
      _selected = -1;
      _showCart = false;
      _showProfile = false;
      _showNotifications = false;
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _openFromNotification(NotificationDestination destination) {
    HapticFeedback.selectionClick();
    setState(() {
      _showNotifications = false;
      _showCart = false;
      _showProfile = false;
      switch (destination) {
        case NotificationDestination.feed:
          _selected = -1;
        case NotificationDestination.chat:
          _selected = _chatIndex;
        case NotificationDestination.elearning:
          _selected = _learnIndex;
        case NotificationDestination.shop:
          _selected = _shopIndex;
        case NotificationDestination.profile:
          _showProfile = true;
          _selected = -1;
      }
    });
    if (destination == NotificationDestination.feed && _scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  // ------------------------------------------------------ drag to dock

  NavDock _nearestDock(Offset position) {
    final size = MediaQuery.of(context).size;
    final distances = <NavDock, double>{
      NavDock.left: position.dx,
      NavDock.right: size.width - position.dx,
      NavDock.top: position.dy,
      NavDock.bottom: size.height - position.dy,
    };
    return distances.entries.reduce((a, b) => a.value <= b.value ? a : b).key;
  }

  void _onDragStart(DragStartDetails details) {
    HapticFeedback.mediumImpact();
    setState(() {
      _dragging = true;
      _dragPos = details.globalPosition;
      _previewDock = _nearestDock(details.globalPosition);
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final preview = _nearestDock(details.globalPosition);
    if (preview != _previewDock) HapticFeedback.selectionClick();
    setState(() {
      _dragPos = details.globalPosition;
      _previewDock = preview;
    });
  }

  void _onDragEnd(DragEndDetails details) {
    HapticFeedback.lightImpact();
    setState(() {
      _dock = _previewDock ?? _nearestDock(_dragPos);
      _dragging = false;
      _previewDock = null;
    });
  }

  EdgeInsets get _feedPadding => switch (_dock) {
    NavDock.bottom => const EdgeInsets.fromLTRB(20, 18, 20, 118),
    NavDock.top => const EdgeInsets.fromLTRB(20, 120, 20, 28),
    _ => const EdgeInsets.fromLTRB(20, 18, 20, 28),
  };

  /// The feed uses a small side gap (not full edge-to-edge) so media is wide
  /// but still breathes from the screen edges. Other sections keep 20px.
  EdgeInsets get _edgeToEdgeFeedPadding =>
      _feedPadding.copyWith(left: 6, right: 6);

  EdgeInsets get _contentMargin => switch (_dock) {
    NavDock.left => const EdgeInsets.only(left: 78),
    NavDock.right => const EdgeInsets.only(right: 78),
    _ => EdgeInsets.zero,
  };

  String get _displayName {
    final session = AuthSession.instance;
    final username = session.username?.trim();
    if (username != null && username.isNotEmpty) return username;
    final email = (session.email ?? widget.email).trim();
    final rawName = email.split('@').first;
    return rawName.isEmpty
        ? 'Innovator'
        : rawName[0].toUpperCase() + rawName.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    // Live avatar from the shared current-user provider so an avatar change on
    // the profile page reflects here (drawer) instantly. Falls back to the
    // locally-loaded avatar until the provider hydrates.
    final liveAvatar = ref.watch(currentUserProvider.select((u) => u?.avatar));
    final drawerAvatar =
        (liveAvatar != null && liveAvatar.trim().isNotEmpty)
            ? liveAvatar
            : _avatarUrl;
    // Live name from shared state so a profile edit reflects in the drawer
    // instantly; falls back to the session-derived name until it hydrates.
    final liveName = ref.watch(currentUserProvider.select((u) => u?.fullName));
    final drawerName = (liveName != null && liveName.trim().isNotEmpty)
        ? liveName.trim()
        : _displayName;
    return Scaffold(
      key: _scaffoldKey,
      drawerScrimColor: _ink.withValues(alpha: .06),
      drawer: GlassDrawer(
        name: drawerName,
        title: 'Premium Member',
        avatarUrl: drawerAvatar,
        isVerified:
            ref.watch(currentUserProvider.select((u) => u?.isVerified)) ?? false,
        notificationBadge: ref.watch(notificationUnreadCountProvider),
        onLogout: _logout,
        onSwitchAccount: _openAccountSwitcher,
        onProfile:
            () => setState(() {
              _showProfile = true;
              _showCart = false;
              _showNotifications = false;
              _selected = -1;
            }),
        onFindFriends: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const FindFriendsPage()),
          );
        },
        onReels: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ReelsPage()),
          );
        },
        onEvents: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const EventsPage()),
          );
        },
        onGetVerified: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const GetVerificationPage()),
          );
        },
        onShop:
            () => setState(() {
              _selected = _shopIndex;
              _showCart = false;
              _showProfile = false;
              _showNotifications = false;
            }),
        onELearning:
            () => setState(() {
              _selected = _learnIndex;
              _showCart = false;
              _showProfile = false;
              _showNotifications = false;
            }),
        onNotifications:
            () {
              // Refresh the unread count so the badge reflects the latest state
              // (it clears once the notifications page marks them read).
              ref.invalidate(notificationsProvider);
              setState(() {
                _showNotifications = true;
                _showProfile = false;
                _showCart = false;
                _selected = -1;
              });
            },
        onPrivacy: () {
          Navigator.of(context).push(
            PageRouteBuilder(
              transitionDuration: const Duration(milliseconds: 380),
              reverseTransitionDuration: const Duration(milliseconds: 280),
              pageBuilder:
                  (_, animation, __) => FadeTransition(
                    opacity: CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                    child: const PrivacyPolicyPage(),
                  ),
            ),
          );
        },
        onSettings: _openSettings,
        onFaq: _openSettings,
        onKmsChanged: (enabled) {
          // Toggle ON → open the KMS (knowledge mode) screen.
          if (!enabled) return;
          Navigator.of(context).pop(); // close the drawer first
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const AuthWrapper()));
        },
      ),
      // Keys keep every layer's element stable when the glow/ghost layers
      // appear mid-drag — otherwise the nav bar's gesture detector would
      // be rebuilt and the active drag gesture lost.
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AnimatedBlobBackground(
            key: ValueKey('background'),
            animate: false,
          ),
          SafeArea(
            key: const ValueKey('content'),
            child: AnimatedPadding(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              padding: _contentMargin,
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder:
                      (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, .03),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                  child:
                      _showNotifications
                          ? NotificationsSection(
                            key: const ValueKey('notifications'),
                            contentPadding: _feedPadding,
                            onOpen: _openFromNotification,
                            onReadChanged: () =>
                                ref.invalidate(notificationsProvider),
                          )
                          : _showProfile
                          ? ProfileSection(
                            key: const ValueKey('profile'),
                            name: _displayName,
                            authUserId: AuthSession.instance.userId,
                            username: AuthSession.instance.username,
                            contentPadding: _feedPadding,
                          )
                          : _showCart
                          ? CartSection(
                            key: const ValueKey('cart'),
                            contentPadding: _feedPadding,
                            onShop: () => setState(() => _showCart = false),
                          )
                          : _selected == _shopIndex
                          ? ShopSection(
                            key: const ValueKey('shop'),
                            contentPadding: _feedPadding,
                            onCartTap:
                                () => setState(() {
                                  _showCart = true;
                                  _showNotifications = false;
                                  _showProfile = false;
                                }),
                          )
                          : _selected == _searchIndex
                          ? SearchSection(
                            key: const ValueKey('search'),
                            contentPadding: _feedPadding,
                          )
                          : _selected == _learnIndex
                          ? ELearningSection(
                            key: const ValueKey('elearning'),
                            contentPadding: _feedPadding,
                          )
                          : _selected == _chatIndex
                          ? ChatSection(
                            key: const ValueKey('chat'),
                            contentPadding: _feedPadding,
                            onThreadActive: (active) {
                              if (_chatThreadActive == active) return;
                              setState(() => _chatThreadActive = active);
                            },
                          )
                          : _selected == _postIndex
                          ? PostSection(
                            key: const ValueKey('post'),
                            authorName: _displayName,
                            avatarUrl: drawerAvatar,
                            contentPadding: _feedPadding,
                            onSubmitPending: _startPendingPost,
                            onPosted: () => setState(() => _selected = -1),
                          )
                          : NewsFeedSection(
                            key: ValueKey('feed-$_feedGeneration'),
                            controller: _scroll,
                            padding: _edgeToEdgeFeedPadding,
                            pendingPost: _pendingPost,
                            onRetryPending: _retryPending,
                            onDismissPending: _dismissPending,
                          ),
                ),
              ),
            ),
          ),
          if (_dragging && _previewDock != null)
            _EdgeGlow(key: const ValueKey('edge-glow'), dock: _previewDock!),
          _buildNav(context),
          // The bar melts into just the logo orb under the finger. Drawn
          // as a separate overlay so the bar's gesture detector stays
          // mounted and keeps receiving the drag events.
          if (_dragging)
            Positioned(
              key: const ValueKey('drag-ghost'),
              left: _dragPos.dx - 30,
              top: _dragPos.dy - 30,
              child: const IgnorePointer(child: _DragGhost()),
            ),
        ],
      ),
    );
  }

  Widget _buildNav(BuildContext context) {
    // Hide the nav bar entirely while a chat thread is open, so the composer
    // sits directly above the keyboard with no floating bar overlapping it.
    if (_chatThreadActive) return const SizedBox.shrink();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final bar = GestureDetector(
      onPanStart: _onDragStart,
      onPanUpdate: _onDragUpdate,
      onPanEnd: _onDragEnd,
      onPanCancel:
          () => setState(() {
            _dragging = false;
            _previewDock = null;
          }),
      // Hidden (not removed) while dragging so the gesture survives;
      // springs into shape whenever it lands on a new edge.
      child: Opacity(
        opacity: _dragging ? 0 : 1,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(_dock),
          tween: Tween(begin: .75, end: 1),
          duration: const Duration(milliseconds: 500),
          curve: Curves.elasticOut,
          builder:
              (context, t, child) => Transform.scale(
                scale: t,
                child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
              ),
          child: LiquidNavBar(
            dock: _dock,
            leading: _navLeading,
            trailing: _navTrailing,
            selectedIndex: _selected,
            onSelect: _onNavSelect,
            onLogoTap: _goToFeed,
            badges: {'Chat': ref.watch(chatUnreadCountProvider)},
          ),
        ),
      ),
    );

    // The same key across all docks keeps the gesture detector's element
    // alive when the bar re-docks or the overlay layers appear.
    const navKey = ValueKey('nav-bar');
    return switch (_dock) {
      // Scaffold shrinks for the keyboard; offset the bar back down so it
      // stays pinned to the screen edge instead of riding up with Post /
      // Attachment. It sits under the keyboard while typing.
      NavDock.bottom => Positioned(
        key: navKey,
        left: 14,
        right: 14,
        bottom: 8 - keyboard,
        child: SafeArea(bottom: keyboard == 0, child: bar),
      ),
      NavDock.top => Positioned(
        key: navKey,
        left: 14,
        right: 14,
        top: 8,
        child: SafeArea(child: bar),
      ),
      NavDock.left => Positioned(
        key: navKey,
        left: 10,
        top: 0,
        bottom: 0,
        child: SafeArea(child: Center(child: bar)),
      ),
      NavDock.right => Positioned(
        key: navKey,
        left: null,
        right: 10,
        top: 0,
        bottom: 0,
        child: SafeArea(child: Center(child: bar)),
      ),
    };
  }
}

/// The logo orb pulsing gently while it's being dragged.
class _DragGhost extends StatelessWidget {
  const _DragGhost();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: .85, end: 1.05),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Transform.scale(scale: t, child: child),
      child: const Opacity(opacity: .92, child: NavLogoOrb(size: 60)),
    );
  }
}

/// Soft glow along the edge the nav bar would dock to if dropped now.
class _EdgeGlow extends StatelessWidget {
  const _EdgeGlow({super.key, required this.dock});

  final NavDock dock;

  @override
  Widget build(BuildContext context) {
    const thickness = 14.0;
    final gradient = switch (dock) {
      NavDock.left => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [_ink.withValues(alpha: .30), _ink.withValues(alpha: 0)],
      ),
      NavDock.right => LinearGradient(
        begin: Alignment.centerRight,
        end: Alignment.centerLeft,
        colors: [_ink.withValues(alpha: .30), _ink.withValues(alpha: 0)],
      ),
      NavDock.top => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_ink.withValues(alpha: .30), _ink.withValues(alpha: 0)],
      ),
      NavDock.bottom => LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [_ink.withValues(alpha: .30), _ink.withValues(alpha: 0)],
      ),
    };

    final glow = IgnorePointer(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(dock),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        builder: (context, t, child) => Opacity(opacity: t, child: child),
        child: DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
      ),
    );

    return switch (dock) {
      NavDock.left => Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        width: thickness,
        child: glow,
      ),
      NavDock.right => Positioned(
        right: 0,
        top: 0,
        bottom: 0,
        width: thickness,
        child: glow,
      ),
      NavDock.top => Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: thickness,
        child: glow,
      ),
      NavDock.bottom => Positioned(
        bottom: 0,
        left: 0,
        right: 0,
        height: thickness,
        child: glow,
      ),
    };
  }
}
