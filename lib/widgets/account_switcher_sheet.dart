import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:innovator/services/account_switch_service.dart';
import 'package:innovator/services/auth_session.dart';
import 'package:innovator/theme/brand_colors.dart';
import 'package:innovator/widgets/cached_feed_image.dart';

/// Bottom sheet that lists every signed-in account, marks the active one, lets
/// the user switch, add a new account, or long-press to remove one.
///
/// It is self-contained: switching/removal go through [AccountSwitchService],
/// and the only things the caller provides are what to do when the user wants
/// to add an account and what to do when the LAST account is removed.
class AccountSwitcherSheet extends ConsumerStatefulWidget {
  const AccountSwitcherSheet({
    super.key,
    required this.onAddAccount,
    required this.onSignedOut,
  });

  /// Called when the user taps "Add account" (push the login flow in add mode).
  final VoidCallback onAddAccount;

  /// Called when the last remaining account is removed (route to login).
  final VoidCallback onSignedOut;

  /// Opens the sheet.
  static Future<void> show(
    BuildContext context, {
    required VoidCallback onAddAccount,
    required VoidCallback onSignedOut,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AccountSwitcherSheet(
        onAddAccount: onAddAccount,
        onSignedOut: onSignedOut,
      ),
    );
  }

  @override
  ConsumerState<AccountSwitcherSheet> createState() =>
      _AccountSwitcherSheetState();
}

class _AccountSwitcherSheetState extends ConsumerState<AccountSwitcherSheet> {
  bool _busy = false;

  Future<void> _switch(String userId) async {
    if (_busy || userId == AuthSession.instance.activeUserId) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _busy = true);
    final switched = await AccountSwitchService.instance.switchTo(ref, userId);
    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.of(context).maybePop();
    if (switched) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Switched account')),
      );
    }
  }

  Future<void> _confirmRemove(AccountRecord acc) async {
    if (_busy) return;
    final label = acc.username.isNotEmpty ? acc.username : acc.email;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Remove account'),
        content: Text(
          'Remove $label from this device? You can add it again by signing '
          'back in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final newActive =
        await AccountSwitchService.instance.removeAccount(ref, acc.userId);
    if (!mounted) return;
    setState(() => _busy = false);

    if (newActive == null) {
      Navigator.of(context).maybePop();
      widget.onSignedOut();
    } else {
      setState(() {}); // Rebuild the list.
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = AuthSession.instance.accounts;
    final activeId = AuthSession.instance.activeUserId;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset + 12),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: BrandColors.muted.withValues(alpha: .35),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 18, 22, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Accounts',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: BrandColors.ink,
                    letterSpacing: -.3,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: accounts.length,
                itemBuilder: (_, i) {
                  final acc = accounts[i];
                  final isActive = acc.userId == activeId;
                  return _AccountTile(
                    account: acc,
                    isActive: isActive,
                    enabled: !_busy,
                    onTap: () => _switch(acc.userId),
                    onLongPress: () => _confirmRemove(acc),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            _AddAccountTile(
              enabled: !_busy,
              onTap: () {
                Navigator.of(context).maybePop();
                widget.onAddAccount();
              },
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.isActive,
    required this.enabled,
    required this.onTap,
    required this.onLongPress,
  });

  final AccountRecord account;
  final bool isActive;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  Widget _avatar() {
    final name = account.username.isNotEmpty ? account.username : account.email;
    final url = account.avatarUrl?.trim();
    final fallback = Center(
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: BrandColors.ink,
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isActive
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [BrandColors.accent, Color(0xFFE59400)],
              )
            : LinearGradient(
                colors: [
                  BrandColors.muted.withValues(alpha: .4),
                  BrandColors.muted.withValues(alpha: .2),
                ],
              ),
      ),
      child: Container(
        width: 46,
        height: 46,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: (url != null && url.isNotEmpty)
            ? CachedFeedImage(
                url: url,
                fit: BoxFit.cover,
                width: 46,
                height: 46,
                memCacheWidth: 112,
                memCacheHeight: 112,
                errorWidget: fallback,
              )
            : fallback,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = account.username.isNotEmpty ? account.username : 'Innovator';
    return InkWell(
      onTap: enabled ? onTap : null,
      onLongPress: enabled ? onLongPress : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          children: [
            _avatar(),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: BrandColors.ink,
                      letterSpacing: -.2,
                    ),
                  ),
                  if (account.email.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      account.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: BrandColors.ink.withValues(alpha: .5),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (isActive)
              const Icon(Icons.check_circle,
                  color: BrandColors.accent, size: 24)
            else
              Icon(Icons.circle_outlined,
                  color: BrandColors.muted.withValues(alpha: .4), size: 22),
          ],
        ),
      ),
    );
  }
}

class _AddAccountTile extends StatelessWidget {
  const _AddAccountTile({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: BrandColors.accent.withValues(alpha: .12),
              ),
              child: const Icon(Icons.add, color: BrandColors.accent),
            ),
            const SizedBox(width: 14),
            const Text(
              'Add account',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: BrandColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
