import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPrefs {
  AppPrefs._();
  static final instance = AppPrefs._();

  static const _kNotifyNew = 'pref_notify_new_apps';
  static const _kNotifyUpd = 'pref_notify_updates';
  static const _kNotifyAnn = 'pref_notify_announcements';
  static const _kWifiOnly = 'pref_wifi_only';
  static const _kAutoInstall = 'pref_auto_install';
  static const _kNotifySub = 'pref_notify_submissions';
  static const _kNotifyChat = 'pref_notify_chat';
  static const _kTheme = 'pref_theme_mode'; // dark (new installs) | light | system | amoled

  Future<bool> notifyNewApps() async =>
      (await SharedPreferences.getInstance()).getBool(_kNotifyNew) ?? true;
  Future<bool> notifyUpdates() async =>
      (await SharedPreferences.getInstance()).getBool(_kNotifyUpd) ?? true;
  Future<bool> notifyAnnouncements() async =>
      (await SharedPreferences.getInstance()).getBool(_kNotifyAnn) ?? true;
  Future<bool> wifiOnly() async =>
      (await SharedPreferences.getInstance()).getBool(_kWifiOnly) ?? false;
  Future<bool> autoInstall() async =>
      (await SharedPreferences.getInstance()).getBool(_kAutoInstall) ?? true;
  Future<bool> notifySubmissions() async =>
      (await SharedPreferences.getInstance()).getBool(_kNotifySub) ?? true;
  Future<bool> notifyChat() async =>
      (await SharedPreferences.getInstance()).getBool(_kNotifyChat) ?? true;
  Future<void> setAutoInstall(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kAutoInstall, v);
  Future<void> setNotifySubmissions(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kNotifySub, v);
  Future<void> setNotifyChat(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kNotifyChat, v);
  /// Saved theme key. Nothing saved yet: a NEW install starts dark (v27, dark-first), while an
  /// install that already finished onboarding keeps the light theme it was using, so the update
  /// never flips anyone's app silently.
  Future<String> themeMode() async {
    final p = await SharedPreferences.getInstance();
    final saved = p.getString(_kTheme);
    if (saved != null) return saved;
    final key = defaultThemeKey(existingInstall: p.getBool('pref_onboarding_done') ?? false);
    // Save the choice now: once onboarding finishes the "existing install" test would flip a new
    // user's theme from dark to light on the next launch.
    try {
      await p.setString(_kTheme, key);
    } catch (_) {}
    return key;
  }

  /// The theme used when nothing is saved (pure, so it can be tested).
  static String defaultThemeKey({required bool existingInstall}) =>
      existingInstall ? 'light' : 'dark';

  Future<void> setNotifyNewApps(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kNotifyNew, v);
  Future<void> setNotifyUpdates(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kNotifyUpd, v);
  Future<void> setNotifyAnnouncements(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kNotifyAnn, v);
  Future<void> setWifiOnly(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kWifiOnly, v);
  Future<void> setThemeMode(String v) async =>
      (await SharedPreferences.getInstance()).setString(_kTheme, v);

  ThemeMode materialThemeMode(String mode) {
    switch (mode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
      case 'amoled':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }
}
