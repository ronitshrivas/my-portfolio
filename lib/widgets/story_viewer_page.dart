import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:innovator/innovator/data/models/story_models.dart';
import 'package:innovator/innovator/providers/innovator_providers.dart';
import 'package:innovator/theme/brand_colors.dart';
import 'package:innovator/widgets/cached_feed_image.dart';
import 'package:innovator/widgets/feed_video_player.dart';

/// Full-screen story viewer: timed progress bars, tap to advance, swipe between
/// authors, image/video/text support, quick reactions, and (own stories) the
/// viewer list. Design stays within the brand palette — no new theme.
class StoryViewerPage extends ConsumerStatefulWidget {
  const StoryViewerPage({
    super.key,
    required this.trays,
    this.initialTrayIndex = 0,
  });

  final List<StoryTrayItem> trays;
  final int initialTrayIndex;

  @override
  ConsumerState<StoryViewerPage> createState() => _StoryViewerPageState();
}

class _StoryViewerPageState extends ConsumerState<StoryViewerPage>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final AnimationController _progress;

  late int _trayIndex;
  int _storyIndex = 0;
  bool _paused = false;

  List<StoryTrayItem> get _trays => widget.trays;
  StoryTrayItem get _tray => _trays[_trayIndex];
  StoryItem get _story => _tray.stories[_storyIndex];

  @override
  void initState() {
    super.initState();
    _trayIndex = widget.initialTrayIndex.clamp(0, _trays.length - 1);
    _pageController = PageController(initialPage: _trayIndex);
    _progress = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      });
    WidgetsBinding.instance.addPostFrameCallback((_) => _startStory());
  }

  @override
  void dispose() {
    _progress.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _startStory() {
    if (_tray.stories.isEmpty) {
      _next();
      return;
    }
    final seconds = _story.isVideo ? 15 : _story.durationSeconds;
    _progress
      ..stop()
      ..reset()
      ..duration = Duration(seconds: seconds <= 0 ? 5 : seconds)
      ..forward();
    _markViewed();
  }

  void _markViewed() {
    final id = _story.id;
    // Fire-and-forget; the tray refreshes its rings when this page pops.
    ref.read(storyApiProvider).recordView(id).catchError((_) {});
  }

  void _next() {
    if (_storyIndex < _tray.stories.length - 1) {
      setState(() => _storyIndex++);
      _startStory();
    } else if (_trayIndex < _trays.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _prev() {
    if (_storyIndex > 0) {
      setState(() => _storyIndex--);
      _startStory();
    } else if (_trayIndex > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  void _onTrayChanged(int i) {
    setState(() {
      _trayIndex = i;
      _storyIndex = 0;
    });
    _startStory();
  }

  void _pause(bool value) {
    setState(() => _paused = value);
    if (value) {
      _progress.stop();
    } else {
      _progress.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _pageController,
        itemCount: _trays.length,
        onPageChanged: _onTrayChanged,
        itemBuilder: (context, trayIdx) {
          final tray = _trays[trayIdx];
          final isActive = trayIdx == _trayIndex;
          final story = (isActive && tray.stories.isNotEmpty)
              ? tray.stories[_storyIndex]
              : (tray.stories.isNotEmpty ? tray.stories.first : null);

          return Stack(
            fit: StackFit.expand,
            children: [
              if (story != null) _StoryContent(story: story),

              // Tap zones: left third = previous, right two-thirds = next.
              Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _prev,
                      onLongPress: () => _pause(true),
                      onLongPressUp: () => _pause(false),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _next,
                      onLongPress: () => _pause(true),
                      onLongPressUp: () => _pause(false),
                    ),
                  ),
                ],
              ),

              // Top: progress bars + author header.
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: Column(
                    children: [
                      _ProgressBars(
                        count: tray.stories.length,
                        activeIndex: isActive ? _storyIndex : 0,
                        controller: _progress,
                        isActiveTray: isActive,
                      ),
                      const SizedBox(height: 10),
                      _Header(
                        tray: tray,
                        story: story,
                        onClose: () => Navigator.of(context).maybePop(),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom: caption + reactions (+ viewers for own stories).
              if (story != null)
                SafeArea(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: _BottomBar(
                      tray: tray,
                      story: story,
                      width: width,
                      onInteractStart: () => _pause(true),
                      onInteractEnd: () => _pause(false),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _StoryContent extends StatelessWidget {
  const _StoryContent({required this.story});
  final StoryItem story;

  @override
  Widget build(BuildContext context) {
    if (story.isText) {
      final bg = _parseColor(story.backgroundColor) ??
          BrandColors.secondarySurface;
      return Container(
        color: bg,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Text(
          story.caption ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 24,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      );
    }
    if (story.isVideo) {
      return FeedVideoPlayer(
        url: story.playbackUrl, // HLS when ready, else the raw file
        posterUrl: story.thumbnailUrl,
        autoplay: true,
        looping: false,
        muted: false,
        showControls: false,
        fit: BoxFit.contain,
        requireVisible: false,
      );
    }
    return CachedFeedImage(
      url: story.mediaUrl,
      fit: BoxFit.contain,
    );
  }

  static Color? _parseColor(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    var h = hex.replaceAll('#', '');
    if (h.length == 6) h = 'FF$h';
    final v = int.tryParse(h, radix: 16);
    return v == null ? null : Color(v);
  }
}

class _ProgressBars extends StatelessWidget {
  const _ProgressBars({
    required this.count,
    required this.activeIndex,
    required this.controller,
    required this.isActiveTray,
  });

  final int count;
  final int activeIndex;
  final AnimationController controller;
  final bool isActiveTray;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(count, (i) {
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == count - 1 ? 0 : 4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 2.6,
                child: AnimatedBuilder(
                  animation: controller,
                  builder: (context, _) {
                    double value;
                    if (!isActiveTray) {
                      value = 0;
                    } else if (i < activeIndex) {
                      value = 1;
                    } else if (i == activeIndex) {
                      value = controller.value;
                    } else {
                      value = 0;
                    }
                    return LinearProgressIndicator(
                      value: value,
                      backgroundColor: Colors.white.withValues(alpha: .35),
                      valueColor: const AlwaysStoppedAnimation(Colors.white),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.tray, required this.story, required this.onClose});

  final StoryTrayItem tray;
  final StoryItem? story;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipOval(
          child: SizedBox(
            width: 34,
            height: 34,
            child: tray.avatar.trim().isEmpty
                ? Container(
                    color: BrandColors.secondarySurface,
                    child: const Icon(Icons.person,
                        color: Colors.white70, size: 18),
                  )
                : CachedFeedImage(url: tray.avatar, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            tray.username,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        IconButton(
          onPressed: onClose,
          icon: const Icon(Icons.close, color: Colors.white),
          splashRadius: 20,
        ),
      ],
    );
  }
}

class _BottomBar extends ConsumerStatefulWidget {
  const _BottomBar({
    required this.tray,
    required this.story,
    required this.width,
    required this.onInteractStart,
    required this.onInteractEnd,
  });

  final StoryTrayItem tray;
  final StoryItem story;
  final double width;
  final VoidCallback onInteractStart;
  final VoidCallback onInteractEnd;

  @override
  ConsumerState<_BottomBar> createState() => _BottomBarState();
}

class _BottomBarState extends ConsumerState<_BottomBar> {
  static const _reactions = <String, String>{
    'like': '👍',
    'love': '❤️',
    'celebrate': '🎉',
    'support': '🙌',
    'insightful': '💡',
    'funny': '😂',
  };

  String? _myReaction;

  @override
  void initState() {
    super.initState();
    _myReaction = widget.story.currentUserReaction;
  }

  @override
  void didUpdateWidget(covariant _BottomBar old) {
    super.didUpdateWidget(old);
    if (old.story.id != widget.story.id) {
      _myReaction = widget.story.currentUserReaction;
    }
  }

  Future<void> _react(String type) async {
    widget.onInteractStart();
    try {
      final result = await ref.read(storyApiProvider).react(widget.story.id, type);
      if (mounted) setState(() => _myReaction = result);
    } catch (_) {
      // Non-fatal; leave the UI as-is.
    } finally {
      widget.onInteractEnd();
    }
  }

  void _showViewers() {
    widget.onInteractStart();
    showModalBottomSheet(
      context: context,
      backgroundColor: BrandColors.canvas,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ViewersSheet(storyId: widget.story.id),
    ).whenComplete(widget.onInteractEnd);
  }

  @override
  Widget build(BuildContext context) {
    final caption = widget.story.caption;
    final showCaption =
        !widget.story.isText && caption != null && caption.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black54, Colors.transparent],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showCaption)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                caption,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.3,
                ),
              ),
            ),
          if (widget.tray.isMine)
            _OwnerRow(
              viewsCount: widget.story.viewsCount,
              onViewers: _showViewers,
            )
          else
            _ReactionRow(
              reactions: _reactions,
              selected: _myReaction,
              onTap: _react,
            ),
        ],
      ),
    );
  }
}

class _ReactionRow extends StatelessWidget {
  const _ReactionRow({
    required this.reactions,
    required this.selected,
    required this.onTap,
  });

  final Map<String, String> reactions;
  final String? selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: reactions.entries.map((e) {
        final isSelected = selected == e.key;
        return GestureDetector(
          onTap: () => onTap(e.key),
          child: AnimatedScale(
            scale: isSelected ? 1.35 : 1.0,
            duration: const Duration(milliseconds: 160),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? BrandColors.accent.withValues(alpha: .3)
                    : Colors.transparent,
              ),
              child: Text(e.value, style: const TextStyle(fontSize: 26)),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _OwnerRow extends StatelessWidget {
  const _OwnerRow({required this.viewsCount, required this.onViewers});

  final int viewsCount;
  final VoidCallback onViewers;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onViewers,
      child: Row(
        children: [
          const Icon(Icons.remove_red_eye, color: Colors.white, size: 18),
          const SizedBox(width: 6),
          Text(
            '$viewsCount ${viewsCount == 1 ? 'view' : 'views'}',
            style: const TextStyle(
              fontFamily: 'Inter',
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          const Text(
            'Viewers',
            style: TextStyle(
              fontFamily: 'Inter',
              color: BrandColors.accent,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Icon(Icons.chevron_right, color: BrandColors.accent, size: 18),
        ],
      ),
    );
  }
}

class _ViewersSheet extends ConsumerStatefulWidget {
  const _ViewersSheet({required this.storyId});
  final String storyId;

  @override
  ConsumerState<_ViewersSheet> createState() => _ViewersSheetState();
}

class _ViewersSheetState extends ConsumerState<_ViewersSheet> {
  late Future<List<StoryViewer>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(storyApiProvider).getViewers(widget.storyId);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      maxChildSize: 0.85,
      builder: (context, scroll) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: BrandColors.muted.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Viewers',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: BrandColors.ink,
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<StoryViewer>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return const Center(child: Text('Could not load viewers.'));
                  }
                  final viewers = snap.data ?? const <StoryViewer>[];
                  if (viewers.isEmpty) {
                    return const Center(child: Text('No views yet.'));
                  }
                  return ListView.separated(
                    controller: scroll,
                    itemCount: viewers.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final v = viewers[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: BrandColors.secondarySurface,
                          backgroundImage: (v.avatar != null &&
                                  v.avatar!.trim().isNotEmpty)
                              ? NetworkImage(v.avatar!)
                              : null,
                          child: (v.avatar == null || v.avatar!.trim().isEmpty)
                              ? const Icon(Icons.person,
                                  color: Colors.white70, size: 18)
                              : null,
                        ),
                        title: Text(
                          v.username,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            color: BrandColors.ink,
                          ),
                        ),
                        trailing: v.reactionType != null
                            ? Text(
                                _emojiFor(v.reactionType!),
                                style: const TextStyle(fontSize: 20),
                              )
                            : null,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  String _emojiFor(String type) {
    switch (type) {
      case 'love':
        return '❤️';
      case 'celebrate':
        return '🎉';
      case 'support':
        return '🙌';
      case 'insightful':
        return '💡';
      case 'funny':
        return '😂';
      default:
        return '👍';
    }
  }
}
