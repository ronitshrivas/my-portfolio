import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One stored account. Everything needed to run the app as that user without
/// re-logging-in, plus the bits the switcher UI shows (username, avatar).
class AccountRecord {
  AccountRecord({
    required this.userId,
    required this.accessToken,
    required this.refreshToken,
    this.username = '',
    this.email = '',
    this.avatarUrl,
  });

  final String userId;
  String accessToken;
  String refreshToken;
  String username;
  String email;
  String? avatarUrl;

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'username': username,
        'email': email,
        'avatarUrl': avatarUrl,
      };

  factory AccountRecord.fromJson(Map<String, dynamic> json) => AccountRecord(
        userId: json['userId']?.toString() ?? '',
        accessToken: json['accessToken']?.toString() ?? '',
        refreshToken: json['refreshToken']?.toString() ?? '',
        username: json['username']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        avatarUrl: (json['avatarUrl'] as String?)?.trim().isEmpty ?? true
            ? null
            : json['avatarUrl'] as String?,
      );
}

/// In-memory + persisted auth session.
///
/// Holds a LIST of signed-in accounts plus the id of the active one. All the
/// legacy getters (`accessToken`, `userId`, …) and legacy methods (`save`,
/// `clear`, `load`) read/write the ACTIVE record, so [DioClient] and every
/// existing call site keep working with no change: "the session" is simply
/// whichever account is active right now.
class AuthSession {
  AuthSession._();
  static final AuthSession instance = AuthSession._();

  // Legacy single-session keys — still read on first launch so an already
  // signed-in user is migrated into the list transparently (no re-login).
  static const _kLegacyAccess = 'auth_access_token';
  static const _kLegacyRefresh = 'auth_refresh_token';
  static const _kLegacyUserId = 'auth_user_id';
  static const _kLegacyUsername = 'auth_username';
  static const _kLegacyEmail = 'auth_email';

  // New multi-account keys.
  static const _kAccounts = 'auth_accounts_v2';
  static const _kActiveId = 'auth_active_user_id';

  // PushService reads the active access token straight out of prefs from a
  // background isolate, so we keep the legacy access-token key mirrored to the
  // active account at all times. Changing this constant means changing
  // PushService._kAccessTokenKey too.
  static const _kMirrorAccess = _kLegacyAccess;

  final List<AccountRecord> _accounts = [];
  String? _activeId;

  /// Set after a successful profile ensure so we skip repeat POSTs. Per-process
  /// (reset on every switch), which is fine — it only guards a best-effort POST.
  bool profileEnsured = false;

  // --------------------------------------------------------------- active view

  AccountRecord? get _active {
    if (_activeId == null) return null;
    for (final a in _accounts) {
      if (a.userId == _activeId) return a;
    }
    return null;
  }

  /// All signed-in accounts (read-only snapshot for the switcher UI).
  List<AccountRecord> get accounts => List.unmodifiable(_accounts);

  String? get activeUserId => _activeId;

  int get accountCount => _accounts.length;

  // ---------------------------------------------------- legacy single-session API
  // (unchanged signatures — the rest of the app still uses these)

  String? get accessToken => _active?.accessToken;
  String? get refreshToken => _active?.refreshToken;
  String? get userId => _active?.userId;
  String? get username => _active?.username;
  String? get email => _active?.email;

  /// Legacy mutable setter. Some screens (e.g. change-email) assign
  /// `AuthSession.instance.email` directly. Updates the active record in
  /// memory and persists it. Fire-and-forget to match the old field-assign
  /// ergonomics; a failed persist still leaves the in-memory value correct.
  set email(String? value) {
    final active = _active;
    if (active == null) return;
    active.email = value ?? '';
    // Persist (and re-mirror the legacy keys) without blocking the caller.
    SharedPreferences.getInstance().then(_persist);
  }
  String? get avatarUrl => _active?.avatarUrl;

  bool get isSignedIn {
    final a = _active;
    return a != null && a.accessToken.isNotEmpty && a.userId.isNotEmpty;
  }

  String get authorizationHeader => 'Bearer ${accessToken ?? ''}';

  /// Loads persisted accounts. Migrates a legacy single session on first run.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _accounts.clear();

    final raw = prefs.getString(_kAccounts);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw);
        if (list is List) {
          for (final e in list) {
            if (e is Map) {
              final rec =
                  AccountRecord.fromJson(Map<String, dynamic>.from(e));
              if (rec.userId.isNotEmpty) _accounts.add(rec);
            }
          }
        }
      } catch (_) {
        // Corrupt blob — fall through to legacy migration / empty.
      }
    }

    // Migrate a legacy single session if the new store is empty.
    if (_accounts.isEmpty) {
      final legacyId = prefs.getString(_kLegacyUserId);
      final legacyAccess = prefs.getString(_kLegacyAccess);
      if (legacyId != null &&
          legacyId.isNotEmpty &&
          legacyAccess != null &&
          legacyAccess.isNotEmpty) {
        _accounts.add(AccountRecord(
          userId: legacyId,
          accessToken: legacyAccess,
          refreshToken: prefs.getString(_kLegacyRefresh) ?? '',
          username: prefs.getString(_kLegacyUsername) ?? '',
          email: prefs.getString(_kLegacyEmail) ?? '',
        ));
      }
    }

    _activeId = prefs.getString(_kActiveId);
    // If the stored active id is missing/invalid, fall back to the first.
    if (_active == null && _accounts.isNotEmpty) {
      _activeId = _accounts.first.userId;
    }
    await _persist(prefs);
  }

  /// Creates or updates the account identified by [userId] and makes it active.
  /// Keeps the legacy signature so login/register/refresh call sites are
  /// unchanged. An existing account with the same id is updated in place
  /// (tokens refreshed), so a re-login never duplicates a row.
  Future<void> save({
    required String accessToken,
    required String refreshToken,
    required String userId,
    required String username,
    required String email,
    String? avatarUrl,
  }) async {
    AccountRecord? existing;
    for (final a in _accounts) {
      if (a.userId == userId) {
        existing = a;
        break;
      }
    }
    if (existing != null) {
      existing.accessToken = accessToken;
      // Refresh may send back an empty refresh token meaning "keep the old one".
      if (refreshToken.isNotEmpty) existing.refreshToken = refreshToken;
      if (username.isNotEmpty) existing.username = username;
      if (email.isNotEmpty) existing.email = email;
      if (avatarUrl != null && avatarUrl.isNotEmpty) {
        existing.avatarUrl = avatarUrl;
      }
    } else {
      _accounts.add(AccountRecord(
        userId: userId,
        accessToken: accessToken,
        refreshToken: refreshToken,
        username: username,
        email: email,
        avatarUrl: avatarUrl,
      ));
    }
    _activeId = userId;
    final prefs = await SharedPreferences.getInstance();
    await _persist(prefs);
  }

  /// Switches the active account to [userId]. Returns false if unknown.
  Future<bool> switchTo(String userId) async {
    final exists = _accounts.any((a) => a.userId == userId);
    if (!exists) return false;
    _activeId = userId;
    profileEnsured = false;
    final prefs = await SharedPreferences.getInstance();
    await _persist(prefs);
    return true;
  }

  /// Updates the cached avatar for an account (for the switcher thumbnails).
  Future<void> setAvatar(String userId, String? avatarUrl) async {
    for (final a in _accounts) {
      if (a.userId == userId) {
        a.avatarUrl = (avatarUrl?.trim().isEmpty ?? true) ? null : avatarUrl;
        final prefs = await SharedPreferences.getInstance();
        await _persist(prefs);
        return;
      }
    }
  }

  /// Removes one account. If it was active, the active id moves to another
  /// account (or null when none remain). Returns the new active id, or null if
  /// no accounts are left.
  Future<String?> removeAccount(String userId) async {
    _accounts.removeWhere((a) => a.userId == userId);
    if (_activeId == userId) {
      _activeId = _accounts.isNotEmpty ? _accounts.first.userId : null;
      profileEnsured = false;
    }
    final prefs = await SharedPreferences.getInstance();
    await _persist(prefs);
    return _activeId;
  }

  /// Legacy "sign out" — clears the ACTIVE account only, matching old behaviour
  /// (the app routes back to login). Other stored accounts are preserved.
  /// Use [clearAll] to wipe every account.
  Future<void> clear() async {
    if (_activeId != null) {
      _accounts.removeWhere((a) => a.userId == _activeId);
    }
    _activeId = _accounts.isNotEmpty ? _accounts.first.userId : null;
    profileEnsured = false;
    final prefs = await SharedPreferences.getInstance();
    await _persist(prefs);
  }

  /// Wipes all accounts (hard reset).
  Future<void> clearAll() async {
    _accounts.clear();
    _activeId = null;
    profileEnsured = false;
    final prefs = await SharedPreferences.getInstance();
    await _persist(prefs);
  }

  // ------------------------------------------------------------------ persist

  Future<void> _persist(SharedPreferences prefs) async {
    await prefs.setString(
      _kAccounts,
      jsonEncode(_accounts.map((a) => a.toJson()).toList()),
    );
    if (_activeId != null) {
      await prefs.setString(_kActiveId, _activeId!);
    } else {
      await prefs.remove(_kActiveId);
    }

    // Mirror the active account into the legacy keys so the push background
    // isolate (which reads prefs directly, not this singleton) always sees the
    // active user's token.
    final active = _active;
    if (active != null) {
      await prefs.setString(_kMirrorAccess, active.accessToken);
      await prefs.setString(_kLegacyRefresh, active.refreshToken);
      await prefs.setString(_kLegacyUserId, active.userId);
      await prefs.setString(_kLegacyUsername, active.username);
      await prefs.setString(_kLegacyEmail, active.email);
    } else {
      await prefs.remove(_kMirrorAccess);
      await prefs.remove(_kLegacyRefresh);
      await prefs.remove(_kLegacyUserId);
      await prefs.remove(_kLegacyUsername);
      await prefs.remove(_kLegacyEmail);
    }
  }
}
