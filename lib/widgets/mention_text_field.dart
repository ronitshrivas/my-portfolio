import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:innovator/innovator/data/models/search_models.dart';
import 'package:innovator/innovator/providers/innovator_providers.dart';
import 'package:innovator/theme/brand_colors.dart';
import 'package:innovator/widgets/cached_feed_image.dart';

/// A [TextField] drop-in that adds @-mention autocomplete. As the user types an
/// `@handle` at the cursor, it shows a floating list of matching users; tapping
/// one replaces the in-progress token with `@username `.
///
/// It is a thin wrapper: pass the same `controller`, `decoration`, `onSubmitted`
/// etc. you'd give a TextField. The mention overlay floats ABOVE the field so it
/// works inside a bottom-docked comment composer.
class MentionTextField extends ConsumerStatefulWidget {
  const MentionTextField({
    super.key,
    required this.controller,
    this.decoration,
    this.onSubmitted,
    this.textInputAction,
    this.minLines,
    this.maxLines = 1,
    this.keyboardType,
    this.autofocus = false,
    this.style,
  });

  final TextEditingController controller;
  final InputDecoration? decoration;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final int? minLines;
  final int? maxLines;
  final TextInputType? keyboardType;
  final bool autofocus;
  final TextStyle? style;

  @override
  ConsumerState<MentionTextField> createState() => _MentionTextFieldState();
}

class _MentionTextFieldState extends ConsumerState<MentionTextField> {
  final _layerLink = LayerLink();
  final _focusNode = FocusNode();
  OverlayEntry? _overlay;

  Timer? _debounce;
  String _query = '';
  List<SearchUserHit> _results = const [];
  bool _loading = false;

  // The [start, end) range in the text that the active @token occupies.
  int _tokenStart = -1;
  int _tokenEnd = -1;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _hide();
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _debounce?.cancel();
    _hide();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged() {
    final sel = widget.controller.selection;
    final text = widget.controller.text;
    // Only act on a collapsed caret (not a range selection).
    if (!sel.isValid || !sel.isCollapsed) {
      _hide();
      return;
    }
    final caret = sel.baseOffset.clamp(0, text.length);

    // Walk back from the caret to find an '@' that starts a mention token.
    var i = caret - 1;
    while (i >= 0) {
      final ch = text[i];
      if (ch == '@') break;
      // A valid handle char: letters, digits, underscore, dot.
      final isHandleChar = RegExp(r'[A-Za-z0-9._]').hasMatch(ch);
      if (!isHandleChar) {
        i = -1;
        break;
      }
      i--;
    }

    if (i < 0) {
      _hide();
      return;
    }
    // '@' must be at string start or preceded by whitespace (not an email).
    if (i > 0) {
      final before = text[i - 1];
      if (!RegExp(r'\s').hasMatch(before)) {
        _hide();
        return;
      }
    }

    final token = text.substring(i + 1, caret); // after '@' up to caret
    _tokenStart = i;
    _tokenEnd = caret;
    _search(token);
  }

  void _search(String token) {
    _query = token;
    _debounce?.cancel();
    // Show the box immediately (even for an empty token right after '@').
    _ensureShown();
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      if (!mounted) return;
      if (token.trim().isEmpty) {
        setState(() {
          _results = const [];
          _loading = false;
        });
        _overlay?.markNeedsBuild();
        return;
      }
      setState(() => _loading = true);
      _overlay?.markNeedsBuild();
      try {
        final hits = await ref.read(searchApiProvider).searchUsers(token.trim());
        if (!mounted || _query != token) return;
        setState(() {
          _results = hits.take(6).toList();
          _loading = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _results = const [];
          _loading = false;
        });
      }
      _overlay?.markNeedsBuild();
    });
  }

  void _pick(SearchUserHit hit) {
    final handle = hit.username?.trim();
    if (handle == null || handle.isEmpty) return;
    if (_tokenStart < 0 || _tokenEnd < 0) return;

    final text = widget.controller.text;
    final before = text.substring(0, _tokenStart);
    final after = text.substring(_tokenEnd.clamp(0, text.length));
    final insert = '@$handle ';
    final newText = '$before$insert$after';
    final caret = (before + insert).length;

    widget.controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: caret),
    );
    _hide();
  }

  void _ensureShown() {
    if (_overlay != null) {
      _overlay!.markNeedsBuild();
      return;
    }
    _overlay = OverlayEntry(builder: _buildOverlay);
    Overlay.of(context).insert(_overlay!);
  }

  void _hide() {
    _overlay?.remove();
    _overlay = null;
    _tokenStart = -1;
    _tokenEnd = -1;
  }

  Widget _buildOverlay(BuildContext context) {
    final showEmpty = !_loading && _results.isEmpty;
    return Positioned(
      width: MediaQuery.of(context).size.width - 24,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        // Float ABOVE the field (comment box is docked at the bottom).
        followerAnchor: Alignment.bottomLeft,
        targetAnchor: Alignment.topLeft,
        offset: const Offset(0, -6),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(16),
          color: Colors.white,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                    ),
                  )
                : showEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          _query.trim().isEmpty
                              ? 'Type a name to mention'
                              : 'No people found',
                          style: TextStyle(
                            fontSize: 13,
                            color: BrandColors.ink.withValues(alpha: .5),
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: _results.length,
                        itemBuilder: (_, i) => _MentionRow(
                          hit: _results[i],
                          onTap: () => _pick(_results[i]),
                        ),
                      ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        decoration: widget.decoration,
        onSubmitted: (v) {
          _hide();
          widget.onSubmitted?.call(v);
        },
        textInputAction: widget.textInputAction,
        minLines: widget.minLines,
        maxLines: widget.maxLines,
        keyboardType: widget.keyboardType,
        autofocus: widget.autofocus,
        style: widget.style,
      ),
    );
  }
}

class _MentionRow extends StatelessWidget {
  const _MentionRow({required this.hit, required this.onTap});

  final SearchUserHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = hit.displayName;
    final handle = hit.username?.trim();
    final avatar = hit.avatar?.trim();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFE9EBF0),
              ),
              child: (avatar != null && avatar.isNotEmpty)
                  ? CachedFeedImage(
                      url: avatar,
                      fit: BoxFit.cover,
                      width: 36,
                      height: 36,
                      memCacheWidth: 96,
                      memCacheHeight: 96,
                      errorWidget: _initial(name),
                    )
                  : _initial(name),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: BrandColors.ink,
                    ),
                  ),
                  if (handle != null && handle.isNotEmpty)
                    Text(
                      '@$handle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: BrandColors.ink.withValues(alpha: .5),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _initial(String name) => Center(
        child: Text(
          name.isEmpty ? '?' : name[0].toUpperCase(),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: BrandColors.ink,
          ),
        ),
      );
}
