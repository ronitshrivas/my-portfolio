import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:innovator/innovator/data/models/feed_models.dart';
import 'package:innovator/innovator/data/sources/feed_api.dart';
import 'package:innovator/models/api_response.dart';
import 'package:innovator/services/sound_player.dart';
import 'package:innovator/theme/brand_colors.dart';
import 'package:innovator/widgets/cached_feed_image.dart';
import 'package:innovator/widgets/feed_video_player.dart';
import 'package:innovator/widgets/news_feed_section.dart'
    show kReactionChoices, reactionEmoji;

/// Full-screen vertical reels feed: one reel per page, autoplay the visible
/// one, infinite scroll via /api/reels pagination. Video plays HLS when ready
/// (FeedVideoPlayer hints VideoFormat.hls for .m3u8), else the raw file.
/// Reuses the brand palette only — no new theme.
class ReelsPage extends StatefulWidget {
  const ReelsPage({super.key});

  @override
  State<ReelsPage> createState() => _ReelsPageState();
}

class _ReelsPageState extends State<ReelsPage> {
  final _api = FeedApi();
  final _controller = PageController();
  final _reels = <FeedPostDto>[];

  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _current = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final page = await _api.getReels(page: 1);
      if (!mounted) return;
      setState(() {
        _reels
          ..clear()
          ..addAll(page.results.where((r) => r.media.isNotEmpty));
        _hasMore = page.hasMore;
        _page = 1;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await _api.getReels(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _reels.addAll(next.results.where((r) => r.media.isNotEmpty));
        _hasMore = next.hasMore;
        _page += 1;
      });
    } catch (_) {
      // Keep what we have; a later swipe retries.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onPageChanged(int i) {
    setState(() => _current = i);
    // Prefetch the next page when nearing the end.
    if (i >= _reels.length - 2) _loadMore();
  }

  void _updateReel(int index, FeedPostDto updated) {
    if (index < 0 || index >= _reels.length) return;
    setState(() => _reels[index] = updated);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Colors.white),
            )
          : _error != null
              ? Center(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.white70),
                  ),
                )
              : _reels.isEmpty
                  ? const Center(
                      child: Text(
                        'No reels yet.',
                        style: TextStyle(color: Colors.white70),
                      ),
                    )
                  : Stack(
                      children: [
                        PageView.builder(
                          controller: _controller,
                          scrollDirection: Axis.vertical,
                          itemCount: _reels.length,
                          onPageChanged: _onPageChanged,
                          itemBuilder: (context, i) => _ReelView(
                            reel: _reels[i],
                            isActive: i == _current,
                            onChanged: (r) => _updateReel(i, r),
                          ),
                        ),
                        SafeArea(
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: IconButton(
                              icon: const Icon(Icons.arrow_back,
                                  color: Colors.white),
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                          ),
                        ),
                      ],
                    ),
    );
  }
}

class _ReelView extends StatefulWidget {
  const _ReelView({
    required this.reel,
    required this.isActive,
    required this.onChanged,
  });

  final FeedPostDto reel;
  final bool isActive;
  final ValueChanged<FeedPostDto> onChanged;

  @override
  State<_ReelView> createState() => _ReelViewState();
}

class _ReelViewState extends State<_ReelView> {
  bool _busy = false;

  FeedPostDto get reel => widget.reel;

  String? get _myReaction =>
      reel.currentUserReactions.isNotEmpty ? reel.currentUserReactions.first : null;

  Future<void> _react(String type) async {
    if (_busy) return;
    HapticFeedback.lightImpact();
    final previous = reel;
    final current = previous.currentUserReactions.isNotEmpty
        ? previous.currentUserReactions.first
        : null;
    final isSame = current == type;
    final next = isSame ? <String>[] : <String>[type];
    final delta = isSame ? -1 : (current != null ? 0 : 1);
    if (!isSame) SoundPlayer.instance.reaction();

    widget.onChanged(previous.copyWith(
      reactionsCount: (previous.reactionsCount + delta).clamp(0, 1 << 30).toInt(),
      currentUserReactions: next,
    ));
    setState(() => _busy = true);
    try {
      await _api.react(postId: previous.id, type: type);
    } on ApiException {
      widget.onChanged(previous);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  final _api = FeedApi();

  void _openReactionPicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: BrandColors.canvas,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final r in kReactionChoices)
              GestureDetector(
                onTap: () {
                  Navigator.pop(ctx);
                  _react(r.type);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(r.emoji, style: const TextStyle(fontSize: 30)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = reel.media.first;
    final reactionGlyph =
        _myReaction != null ? reactionEmoji(_myReaction!) : null;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Video (HLS-preferring via playbackUrl), poster while buffering.
        if (media.isVideo)
          FeedVideoPlayer(
            url: media.playbackUrl,
            posterUrl: media.thumbnail,
            autoplay: widget.isActive,
            looping: true,
            muted: false,
            showControls: false,
            fit: BoxFit.contain,
            requireVisible: false,
          )
        else
          CachedFeedImage(url: media.file, fit: BoxFit.contain),

        // Bottom gradient for legibility.
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.center,
                colors: [Colors.black54, Colors.transparent],
              ),
            ),
          ),
        ),

        // Author + caption.
        Positioned(
          left: 16,
          right: 90,
          bottom: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipOval(
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: (reel.avatar ?? '').isEmpty
                          ? Container(
                              color: BrandColors.secondarySurface,
                              child: const Icon(Icons.person,
                                  color: Colors.white70, size: 18),
                            )
                          : CachedFeedImage(
                              url: reel.avatar!, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    reel.username ?? 'User',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              if ((reel.content ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  reel.content!.trim(),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    color: Colors.white,
                    fontSize: 14,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),

        // Right action rail.
        Positioned(
          right: 12,
          bottom: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RailButton(
                child: reactionGlyph != null
                    ? Text(reactionGlyph, style: const TextStyle(fontSize: 30))
                    : const Icon(Icons.favorite_border_rounded,
                        color: Colors.white, size: 30),
                label: '${reel.reactionsCount}',
                onTap: () => _react('like'),
                onLongPress: _openReactionPicker,
              ),
              const SizedBox(height: 20),
              _RailButton(
                child: const Icon(Icons.chat_bubble_outline_rounded,
                    color: Colors.white, size: 28),
                label: '${reel.commentsCount}',
                onTap: () {},
              ),
              const SizedBox(height: 20),
              _RailButton(
                child: const Icon(Icons.repeat_rounded,
                    color: Colors.white, size: 28),
                label: '${reel.shareCount}',
                onTap: () {},
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.child,
    required this.label,
    required this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          child,
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Inter',
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
