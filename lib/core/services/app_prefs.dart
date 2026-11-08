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
  static const _kTheme = 'pref_theme_mode'; // light (default) | system | dark | amoled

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
  Future<String> themeMode() async =>
      (await SharedPreferences.getInstance()).getString(_kTheme) ?? 'light';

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
