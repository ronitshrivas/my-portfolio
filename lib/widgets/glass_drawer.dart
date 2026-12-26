import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/brand_colors.dart';
import 'cached_feed_image.dart';
import 'liquid_pressable.dart';
import 'wave_fill_painter.dart';

const _ink = BrandColors.ink;

class GlassDrawerItem {
  const GlassDrawerItem({
    required this.icon,
    required this.label,
    this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final int badgeCount;
}

class GlassDrawer extends StatelessWidget {
  const GlassDrawer({
    super.key,
    required this.name,
    required this.title,
    required this.onLogout,
    this.avatarUrl,
    this.onShop,
    this.onELearning,
    this.onProfile,
    this.onSwitchAccount,
    this.onFindFriends,
    this.onReels,
    this.onEvents,
    this.onNotifications,
    this.onPrivacy,
    this.onSettings,
    this.onFaq,
    this.onKmsChanged,
    this.onGetVerified,
    this.notificationBadge = 0,
    this.isVerified = false,
  });

  final String name;
  final String title;
  final String? avatarUrl;
  final VoidCallback onLogout;
  final VoidCallback? onShop;
  final VoidCallback? onELearning;
  final VoidCallback? onProfile;
  final VoidCallback? onSwitchAccount;
  final VoidCallback? onFindFriends;
  final VoidCallback? onReels;
  final VoidCallback? onEvents;
  final VoidCallback? onNotifications;
  final VoidCallback? onPrivacy;
  final VoidCallback? onSettings;
  final VoidCallback? onFaq;
  final ValueChanged<bool>? onKmsChanged;
  final VoidCallback? onGetVerified;
  final int notificationBadge;
  final bool isVerified;

  /// Let the liquid wobble play before the drawer slides away.
  void _closeThen(BuildContext context, VoidCallback? action) {
    Future.delayed(const Duration(milliseconds: 260), () {
      if (context.mounted) {
        Navigator.of(context).pop();
        action?.call();
      }
    });
  }

  List<GlassDrawerItem> get _items => [
    GlassDrawerItem(
      icon: Icons.person_outline_rounded,
      label: 'Profile',
      onTap: onProfile,
    ),
    GlassDrawerItem(
      icon: Icons.person_search_rounded,
      label: 'Find friends',
      onTap: onFindFriends,
    ),
    GlassDrawerItem(
      icon: Icons.video_collection_outlined,
      label: 'Reels',
      onTap: onReels,
    ),
    GlassDrawerItem(
      icon: Icons.event_outlined,
      label: 'Events',
      onTap: onEvents,
    ),
    GlassDrawerItem(
      icon: Icons.verified_rounded,
      label: isVerified ? 'Verified' : 'Get Verification Badge',
      onTap: onGetVerified,
    ),
    GlassDrawerItem(
      icon: Icons.notifications_none_rounded,
      label: 'Notification',
      onTap: onNotifications,
      badgeCount: notificationBadge,
    ),
    GlassDrawerItem(
      icon: Icons.storefront_outlined,
      label: 'Shop',
      onTap: onShop,
    ),
    GlassDrawerItem(
      icon: Icons.school_outlined,
      label: 'E-learning',
      onTap: onELearning,
    ),
    GlassDrawerItem(
      icon: Icons.shield_outlined,
      label: 'Privacy & Policy',
      onTap: onPrivacy,
    ),
    GlassDrawerItem(
      icon: Icons.settings_outlined,
      label: 'Settings',
      onTap: onSettings,
    ),
    GlassDrawerItem(
      icon: Icons.help_outline_rounded,
      label: 'FAQ',
      onTap: onFaq,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(32);

    // The panel floats clear of every screen edge so all four rounded
    // corners actually show — a curved sheet of glass, not a slab.
    return Drawer(
      width: 316,
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 12, 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: _ink.withValues(alpha: .06),
                blurRadius: 42,
                offset: const Offset(4, 16),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
              child: _LiquidDrawerSurface(
                child: SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ProfileHeader(
                        name: name,
                        title: title,
                        avatarUrl: avatarUrl,
                        isVerified: isVerified,
                        onTap: onSwitchAccount != null
                            ? () => _closeThen(context, onSwitchAccount)
                            : (onProfile == null
                                ? null
                                : () => _closeThen(context, onProfile)),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        child: _KmsSwitchRow(onChanged: onKmsChanged),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Container(
                          height: 1,
                          color: _ink.withValues(alpha: .06),
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
                          children: [
                            for (final item in _items)
                              _DrawerTile(
                                icon: item.icon,
                                label: item.label,
                                onTap: () => _closeThen(context, item.onTap),
                                badgeCount: item.badgeCount,
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Container(
                          height: 1,
                          color: _ink.withValues(alpha: .06),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                        child: _DrawerTile(
                          icon: Icons.logout_rounded,
                          label: 'Logout',
                          destructive: true,
                          onTap: () => _closeThen(context, onLogout),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Near-clear glass fill with a soft liquid pool waving at the bottom.
class _LiquidDrawerSurface extends StatefulWidget {
  const _LiquidDrawerSurface({required this.child});

  final Widget child;

  @override
  State<_LiquidDrawerSurface> createState() => _LiquidDrawerSurfaceState();
}

class _LiquidDrawerSurfaceState extends State<_LiquidDrawerSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _wave,
      builder: (context, child) {
        final phase = _wave.value * 2 * pi;
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: .035),
                Colors.white.withValues(alpha: .01),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: .14),
              width: 1.0,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: WaveFillPainter(
                  phase: phase + 1.4,
                  fill: .26,
                  color: BrandColors.accent.withValues(alpha: .03),
                  amplitude: 7,
                  frequency: 1.25,
                ),
              ),
              CustomPaint(
                painter: WaveFillPainter(
                  phase: phase,
                  fill: .16,
                  color: Colors.white.withValues(alpha: .025),
                  amplitude: 4.5,
                  frequency: 1.6,
                ),
              ),
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, .35, 1],
                      colors: [
                        Colors.white.withValues(alpha: .06),
                        Colors.white.withValues(alpha: .0),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              child!,
            ],
          ),
        );
      },
      child: widget.child,
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.title,
    this.avatarUrl,
    this.onTap,
    this.isVerified = false,
  });

  final String name;
  final String title;
  final String? avatarUrl;
  final VoidCallback? onTap;
  final bool isVerified;

  static Widget _initialAvatar(String name) => Center(
    child: Text(
      name.isEmpty ? '?' : name[0].toUpperCase(),
      style: const TextStyle(
        fontSize: 23,
        fontWeight: FontWeight.w700,
        color: _ink,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
      child: Row(
        children: [
          // Gradient ring around the avatar for a premium touch. Swap the
          // inner container for a real photo when one is available.
          Container(
            padding: const EdgeInsets.all(2.5),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [BrandColors.secondarySurface, Color(0xFF8A93A8)],
              ),
            ),
            child: Container(
              width: 58,
              height: 58,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: .98),
                    Colors.white.withValues(alpha: .6),
                  ],
                ),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child:
                  (avatarUrl != null && avatarUrl!.trim().isNotEmpty)
                      ? CachedFeedImage(
                        url: avatarUrl!.trim(),
                        fit: BoxFit.cover,
                        width: 58,
                        height: 58,
                        memCacheWidth: 128,
                        memCacheHeight: 128,
                        errorWidget: _initialAvatar(name),
                      )
                      : _initialAvatar(name),
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                    letterSpacing: -.3,
                  ),
                ),
                if (isVerified) ...[
                  const SizedBox(height: 6),
                  const _DrawerInnovatorBadge(),
                ],
                const SizedBox(height: 5),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: _ink.withValues(alpha: .5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return LiquidPressable(
      onTap: onTap!,
      borderRadius: BorderRadius.circular(22),
      rippleColor: _ink,
      intensity: .55,
      child: content,
    );
  }
}

/// Compact Innovator title badge used in the drawer header.
class _DrawerInnovatorBadge extends StatelessWidget {
  const _DrawerInnovatorBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE0A800), BrandColors.accent],
        ),
        boxShadow: [
          BoxShadow(
            color: BrandColors.accent.withValues(alpha: .28),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome_rounded, size: 12, color: Colors.white),
          SizedBox(width: 5),
          Text(
            'Innovator',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: .2,
            ),
          ),
          SizedBox(width: 3),
          Icon(Icons.verified_rounded, size: 12, color: Colors.white),
        ],
      ),
    );
  }
}

/// Liquid glass toggle for switching into KMS mode.
class _KmsSwitchRow extends StatefulWidget {
  const _KmsSwitchRow({this.onChanged});

  final ValueChanged<bool>? onChanged;

  @override
  State<_KmsSwitchRow> createState() => _KmsSwitchRowState();
}

class _KmsSwitchRowState extends State<_KmsSwitchRow> {
  bool _enabled = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: Colors.white.withValues(alpha: .12),
        border: Border.all(color: Colors.white.withValues(alpha: .22)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (_enabled ? BrandColors.accent : Colors.white).withValues(
                alpha: _enabled ? .22 : .14,
              ),
              border: Border.all(color: Colors.white.withValues(alpha: .22)),
            ),
            child: Icon(
              Icons.swap_horiz_rounded,
              size: 18,
              color: _enabled ? BrandColors.accent : _ink.withValues(alpha: .7),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _enabled ? 'KMS mode' : 'Switch to KMS',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _ink.withValues(alpha: .85),
                    letterSpacing: -.1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _enabled
                      ? 'Tap to return to Innovator'
                      : 'Open knowledge mode',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: _ink.withValues(alpha: .45),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _enabled,
            activeThumbColor: Colors.white,
            activeTrackColor: BrandColors.accent,
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: _ink.withValues(alpha: .18),
            onChanged: (value) {
              HapticFeedback.selectionClick();
              setState(() => _enabled = value);
              widget.onChanged?.call(value);
            },
          ),
        ],
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? const Color(0xFFC0392B) : _ink;

    return LiquidPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      rippleColor: color,
      intensity: .55,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .14),
                border: Border.all(color: Colors.white.withValues(alpha: .22)),
              ),
              child: Icon(icon, size: 18, color: color.withValues(alpha: .75)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: color.withValues(alpha: destructive ? .85 : .8),
                ),
              ),
            ),
            if (badgeCount > 0) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFC0392B),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  '+${badgeCount > 99 ? 99 : badgeCount}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (!destructive)
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: _ink.withValues(alpha: .3),
              ),
          ],
        ),
      ),
    );
  }
}
