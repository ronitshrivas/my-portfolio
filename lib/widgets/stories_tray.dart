import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:innovator/innovator/data/models/story_models.dart';
import 'package:innovator/innovator/providers/innovator_providers.dart';
import 'package:innovator/services/auth_session.dart';
import 'package:innovator/theme/brand_colors.dart';
import 'package:innovator/widgets/cached_feed_image.dart';
import 'package:innovator/widgets/story_viewer_page.dart';

/// Riverpod provider that loads the stories tray (own + followed, grouped).
final storyTrayProvider =
    FutureProvider.autoDispose<List<StoryTrayItem>>((ref) async {
  return ref.watch(storyApiProvider).getTray();
});

/// Horizontal stories row shown at the top of the feed. Reuses the brand
/// palette and glass look — no new theme.
class StoriesTray extends ConsumerWidget {
  const StoriesTray({super.key, this.onCreate});

  /// Called when the user taps the "+ Your story" ring.
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trayAsync = ref.watch(storyTrayProvider);

    return trayAsync.when(
      loading: () => const _TraySkeleton(),
      error: (_, __) => const SizedBox.shrink(),
      data: (tray) {
        final myId = AuthSession.instance.userId ?? '';
        final mine = tray.where((t) => t.isMine).toList();
        final others = tray.where((t) => !t.isMine).toList();
        final myTray = mine.isNotEmpty ? mine.first : null;

        return SizedBox(
          height: 108,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            itemCount: others.length + 1, // +1 for "Your story"
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              if (index == 0) {
                return _MyStoryBubble(
                  tray: myTray,
                  onCreate: onCreate,
                  onOpen: myTray == null
                      ? null
                      : () => _open(context, ref, tray, myId),
                );
              }
              final item = others[index - 1];
              return _StoryBubble(
                item: item,
                onTap: () => _open(context, ref, tray, item.authorId),
              );
            },
          ),
        );
      },
    );
  }

  void _open(
    BuildContext context,
    WidgetRef ref,
    List<StoryTrayItem> tray,
    String startAuthorId,
  ) async {
    final startIndex =
        tray.indexWhere((t) => t.authorId == startAuthorId).clamp(0, tray.length - 1);
    await Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, __, ___) =>
            StoryViewerPage(trays: tray, initialTrayIndex: startIndex),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
    // Refresh seen-rings when the viewer closes.
    ref.invalidate(storyTrayProvider);
  }
}

class _StoryBubble extends StatelessWidget {
  const _StoryBubble({required this.item, required this.onTap});

  final StoryTrayItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Ring(
              seen: item.allViewed,
              child: _Avatar(url: item.avatar),
            ),
            const SizedBox(height: 6),
            Text(
              item.username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                color: BrandColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MyStoryBubble extends StatelessWidget {
  const _MyStoryBubble({this.tray, this.onCreate, this.onOpen});

  final StoryTrayItem? tray;
  final VoidCallback? onCreate;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final hasStory = tray != null && tray!.stories.isNotEmpty;
    return SizedBox(
      width: 72,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: hasStory ? onOpen : onCreate,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                _Ring(
                  seen: hasStory ? tray!.allViewed : true,
                  child: _Avatar(url: tray?.avatar ?? ''),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: GestureDetector(
                    onTap: onCreate,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: BrandColors.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: BrandColors.canvas, width: 2),
                      ),
                      child: const Icon(Icons.add,
                          size: 15, color: BrandColors.secondarySurface),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Your story',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 11.5,
              color: BrandColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// Gold gradient ring for unseen, muted ring for seen — reuses brand accent.
class _Ring extends StatelessWidget {
  const _Ring({required this.child, required this.seen});

  final Widget child;
  final bool seen;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 66,
      height: 66,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: seen
            ? null
            : const SweepGradient(
                colors: [
                  BrandColors.accent,
                  Color(0xFFFFD873),
                  BrandColors.accent,
                ],
              ),
        color: seen ? BrandColors.muted.withValues(alpha: .35) : null,
      ),
      child: Container(
        padding: const EdgeInsets.all(2.5),
        decoration: const BoxDecoration(
          color: BrandColors.canvas,
          shape: BoxShape.circle,
        ),
        child: child,
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: url.trim().isEmpty
          ? Container(
              color: BrandColors.secondarySurface,
              child: const Icon(Icons.person, color: Colors.white54, size: 26),
            )
          : CachedFeedImage(
              url: url,
              width: 56,
              height: 56,
              fit: BoxFit.cover,
            ),
    );
  }
}

class _TraySkeleton extends StatelessWidget {
  const _TraySkeleton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        itemCount: 5,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, __) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                color: BrandColors.muted.withValues(alpha: .18),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 44,
              height: 10,
              decoration: BoxDecoration(
                color: BrandColors.muted.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
