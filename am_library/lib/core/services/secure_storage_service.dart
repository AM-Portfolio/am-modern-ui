import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'web_session_change.dart';

/// Service for securely storing sensitive data like tokens.
///
/// **In-memory cache layer**: After the first read (or after [saveAccessToken]
/// is called at login), values are served from memory. This means every service
/// that calls [getAccessToken] or [getUserId] is automatically cache-hot — no
/// changes needed in any service file.
class SecureStorageService {
  SecureStorageService()
    : _storage = const FlutterSecureStorage(
        aOptions: AndroidOptions(encryptedSharedPreferences: true),
      );
  final FlutterSecureStorage _storage;

  // ── In-memory cache ──────────────────────────────────────────────────────
  // Static so all instances share the same cache (singleton-like behaviour).
  static String? _cachedAccessToken;
  static String? _cachedUserId;
  static String? _cachedUserEmail;
  static String? _cachedUserDisplayName;
  static String? _cachedUserPhotoUrl;

  // Keys
  static const String _accessTokenKey = 'access_token';
  static const String _refreshTokenKey = 'refresh_token';
  static const String _userIdKey = 'user_id';
  static const String _userEmailKey = 'user_email';
  static const String _userDisplayNameKey = 'user_display_name';
  static const String _userPhotoUrlKey = 'user_photo_url';
  static const String _tokenExpiryKey = 'token_expiry';
  static const String _lastAppUnlockAtKey = 'last_app_unlock_at';

  static const String _cookieSessionMarker = 'bff_cookie_session';

  static String get _fallbackToken {
    const token = String.fromEnvironment('AM_DEV_TOKEN');
    if (token.isEmpty ||
        token == 'mock_dev_token' ||
        token == 'your-dev-token') {
      return '';
    }
    return token;
  }

  static String get _fallbackUserId {
    const userId = String.fromEnvironment('AM_DEV_USER_ID');
    if (userId.isEmpty ||
        userId == 'local-dev-user' ||
        userId == 'your-dev-user-id') {
      return '';
    }
    return userId;
  }

  static String get _fallbackUserEmail {
    const email = String.fromEnvironment('AM_DEV_USER_EMAIL');
    if (email.isNotEmpty) return email;
    return '';
  }

  // ── Token ────────────────────────────────────────────────────────────────

  /// Save access token — writes to both in-memory cache and secure storage.
  Future<void> saveAccessToken(String token) async {
    _cachedAccessToken = token;
    await _storage.write(key: _accessTokenKey, value: token);
  }

  /// Get access token — cache-first; optional expiry validation for authenticated calls.
  Future<String?> getAccessToken({bool checkExpiry = true}) async {
    if (_cachedAccessToken != null && _cachedAccessToken!.isNotEmpty) {
      if (_cachedAccessToken == _cookieSessionMarker) {
        return _cachedAccessToken;
      }
      if (checkExpiry && _isJwtExpired(_cachedAccessToken!)) {
        return null;
      }
      return _cachedAccessToken;
    }
    if (checkExpiry && await isTokenExpired()) {
      return null;
    }
    final token = await _storage.read(key: _accessTokenKey);
    if (token == null || token.isEmpty || token == 'mock_dev_token') {
      final fallback = _fallbackToken;
      if (fallback.isNotEmpty) {
        _cachedAccessToken = fallback;
        return fallback;
      }
      return null;
    }
    _cachedAccessToken = token;
    return token;
  }

  // ── Refresh token ────────────────────────────────────────────────────────

  /// Save refresh token
  Future<void> saveRefreshToken(String token) async {
    await _storage.write(key: _refreshTokenKey, value: token);
  }

  /// Get refresh token
  Future<String?> getRefreshToken() async =>
      _storage.read(key: _refreshTokenKey);

  // ── User ID ──────────────────────────────────────────────────────────────

  /// Save user ID — writes to both in-memory cache and secure storage.
  Future<void> saveUserId(String userId) async {
    final previousUserId = kIsWeb ? await _storage.read(key: _userIdKey) : null;
    _cachedUserId = userId;
    await _storage.write(key: _userIdKey, value: userId);
    if (kIsWeb && previousUserId != userId) notifyWebSessionChange();
  }

  /// Get user ID — returns from in-memory cache if available.
  Future<String?> getUserId() async {
    if (_cachedUserId != null && _cachedUserId!.isNotEmpty) {
      return _cachedUserId;
    }
    final userId = await _storage.read(key: _userIdKey);
    if (userId == null || userId.isEmpty || userId == 'local-dev-user') {
      final fallback = _fallbackUserId;
      if (fallback.isNotEmpty) {
        _cachedUserId = fallback;
        return fallback;
      }
      return null;
    }
    _cachedUserId = userId;
    return userId;
  }

  // ── User email ───────────────────────────────────────────────────────────

  /// Save user email — writes to both in-memory cache and secure storage.
  Future<void> saveUserEmail(String email) async {
    _cachedUserEmail = email;
    await _storage.write(key: _userEmailKey, value: email);
  }

  /// Get user email — returns from in-memory cache if available.
  Future<String?> getUserEmail() async {
    if (_cachedUserEmail != null && _cachedUserEmail!.isNotEmpty) {
      return _cachedUserEmail;
    }
    final email = await _storage.read(key: _userEmailKey);
    if (email == null || email.isEmpty) {
      final fallback = _fallbackUserEmail;
      if (fallback.isNotEmpty) {
        _cachedUserEmail = fallback;
        return fallback;
      }
      return null;
    }
    _cachedUserEmail = email;
    return email;
  }

  // ── User display name ───────────────────────────────────────────────────

  /// Save user display name — writes to both in-memory cache and secure storage.
  Future<void> saveUserDisplayName(String displayName) async {
    _cachedUserDisplayName = displayName;
    await _storage.write(key: _userDisplayNameKey, value: displayName);
  }

  /// Get user display name — returns from in-memory cache if available.
  Future<String?> getUserDisplayName() async {
    if (_cachedUserDisplayName != null && _cachedUserDisplayName!.isNotEmpty) {
      return _cachedUserDisplayName;
    }
    final name = await _storage.read(key: _userDisplayNameKey);
    if (name == null || name.isEmpty) {
      return null;
    }
    _cachedUserDisplayName = name;
    return name;
  }

  /// Save the auth-provider profile photo URL for session restore.
  Future<void> saveUserPhotoUrl(String photoUrl) async {
    _cachedUserPhotoUrl = photoUrl;
    await _storage.write(key: _userPhotoUrlKey, value: photoUrl);
  }

  /// Get the auth-provider profile photo URL saved at login.
  Future<String?> getUserPhotoUrl() async {
    if (_cachedUserPhotoUrl != null && _cachedUserPhotoUrl!.isNotEmpty) {
      return _cachedUserPhotoUrl;
    }
    final photoUrl = await _storage.read(key: _userPhotoUrlKey);
    if (photoUrl == null || photoUrl.isEmpty) return null;
    _cachedUserPhotoUrl = photoUrl;
    return photoUrl;
  }

  // ── App lock (mobile) ────────────────────────────────────────────────────

  Future<void> saveLastAppUnlockAt(DateTime unlockedAt) async {
    await _storage.write(
      key: _lastAppUnlockAtKey,
      value: unlockedAt.toIso8601String(),
    );
  }

  Future<DateTime?> getLastAppUnlockAt() async {
    final raw = await _storage.read(key: _lastAppUnlockAtKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> clearLastAppUnlockAt() async {
    await _storage.delete(key: _lastAppUnlockAtKey);
  }

  // ── Expiry ───────────────────────────────────────────────────────────────

  /// Save token expiry timestamp
  Future<void> saveTokenExpiry(DateTime expiry) async {
    await _storage.write(key: _tokenExpiryKey, value: expiry.toIso8601String());
  }

  /// Get token expiry timestamp
  Future<DateTime?> getTokenExpiry() async {
    final expiryStr = await _storage.read(key: _tokenExpiryKey);
    if (expiryStr != null) {
      return DateTime.parse(expiryStr);
    }
    return DateTime.now().add(const Duration(days: 365));
  }

  /// Helper to check if a JWT token string is expired
  bool _isJwtExpired(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return true; // Invalid token format
      
      final payload = parts[1];
      final normalized = base64Url.normalize(payload);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final claims = jsonDecode(decoded) as Map<String, dynamic>;
      
      final exp = claims['exp'] as int?;
      if (exp == null) return false; // No expiry claim, treat as not expired
      
      final expiryTime = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
      return DateTime.now().isAfter(expiryTime);
    } catch (_) {
      return true; // If parsing fails, treat as expired/invalid
    }
  }

  /// Check if token is expired
  Future<bool> isTokenExpired() async {
    final token = await _storage.read(key: _accessTokenKey);
    if (token == null || token.isEmpty) return true;
    if (token == _cookieSessionMarker) return false;
    if (token == 'mock_dev_token') return false;
    
    // Check JWT exp claim first
    if (_isJwtExpired(token)) {
      return true;
    }
    
    final expiry = await getTokenExpiry();
    if (expiry == null) return true;
    return DateTime.now().isAfter(expiry);
  }

  // ── Cache management ─────────────────────────────────────────────────────

  /// Evict the in-memory cache without touching secure storage.
  /// Call when you want the next read to re-hydrate from storage.
  static void evictCache() {
    _cachedAccessToken = null;
    _cachedUserId = null;
    _cachedUserEmail = null;
    _cachedUserDisplayName = null;
    _cachedUserPhotoUrl = null;
  }

  Future<void> saveCookieSessionUser({
    required String userId,
    required String email,
    String? displayName,
  }) async {
    await saveUserEmail(email);
    if (displayName != null && displayName.isNotEmpty) {
      await saveUserDisplayName(displayName);
    }
    await saveAccessToken(_cookieSessionMarker);
    await saveTokenExpiry(DateTime.now().add(const Duration(days: 7)));
    await saveUserId(userId);
  }

  // ── Clearing ─────────────────────────────────────────────────────────────

  /// Clear all stored data (persistent + in-memory cache).
  Future<void> clearAll() async {
    final hadSession = kIsWeb && await _storage.containsKey(key: _userIdKey);
    evictCache();
    await _storage.deleteAll();
    if (hadSession) notifyWebSessionChange();
  }

  /// Clear only authentication data (persistent + in-memory cache).
  Future<void> clearAuthData() async {
    final hadSession = kIsWeb && await _storage.containsKey(key: _userIdKey);
    evictCache();
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _userIdKey);
    await _storage.delete(key: _userEmailKey);
    await _storage.delete(key: _userDisplayNameKey);
    await _storage.delete(key: _userPhotoUrlKey);
    await _storage.delete(key: _tokenExpiryKey);
    await _storage.delete(key: _lastAppUnlockAtKey);
    if (hadSession) notifyWebSessionChange();
  }
}
