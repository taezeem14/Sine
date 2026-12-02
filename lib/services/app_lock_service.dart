import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLockService {
  AppLockService._();

  static const String _keyLockEnabled = 'sine_app_lock_enabled_v1';
  static const String _keyPinHash = 'sine_app_lock_pin_hash_v1';

  static bool isUnlockedThisSession = false;
  static DateTime? _lifecycleSuppressionUntil;
  static DateTime? _lastPausedAt;

  /// Suppresses auto-lock across in-app OS sheets (SAF picker, Share, Permissions, external video).
  static void suppressNextLifecycleLock({
    Duration window = const Duration(minutes: 2),
  }) {
    final candidate = DateTime.now().add(window);
    if (_lifecycleSuppressionUntil == null ||
        candidate.isAfter(_lifecycleSuppressionUntil!)) {
      _lifecycleSuppressionUntil = candidate;
    }
  }

  /// Replaces a long suppression window with a short grace period once an OS sheet returns.
  static void finishTransientSystemFlow({
    Duration grace = const Duration(milliseconds: 1500),
  }) {
    _lifecycleSuppressionUntil = DateTime.now().add(grace);
  }

  static bool get isLifecycleLockSuppressed =>
      _lifecycleSuppressionUntil != null &&
      DateTime.now().isBefore(_lifecycleSuppressionUntil!);

  static void markAppPaused() {
    if (isLifecycleLockSuppressed) return;
    _lastPausedAt ??= DateTime.now();
  }

  static bool consumeShouldRelockOnResume({
    Duration minBackgroundDuration = const Duration(seconds: 2),
  }) {
    if (isLifecycleLockSuppressed) {
      _lastPausedAt = null;
      return false;
    }
    final pausedAt = _lastPausedAt;
    _lastPausedAt = null;
    if (pausedAt == null) return false;
    if (DateTime.now().difference(pausedAt) >= minBackgroundDuration) {
      isUnlockedThisSession = false;
      return true;
    }
    return false;
  }

  static String _hashPin(String pin) {
    final bytes = utf8.encode('sine_salt_${pin.trim()}');
    return sha256.convert(bytes).toString();
  }

  static Future<bool> isLockEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getBool(_keyLockEnabled) ?? false) && (prefs.getString(_keyPinHash) != null);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> hasPinSetup() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_keyPinHash) != null;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> verifyPin(String pin) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedHash = prefs.getString(_keyPinHash);
      if (storedHash == null) return false;
      return storedHash == _hashPin(pin);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setPin(String pin) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hash = _hashPin(pin);
      await prefs.setString(_keyPinHash, hash);
      await prefs.setBool(_keyLockEnabled, true);
      isUnlockedThisSession = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setLockEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyLockEnabled, enabled);
      if (!enabled) {
        isUnlockedThisSession = true;
      }
    } catch (_) {}
  }

  static Future<void> removePin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyPinHash);
      await prefs.setBool(_keyLockEnabled, false);
      isUnlockedThisSession = true;
    } catch (_) {}
  }
}
