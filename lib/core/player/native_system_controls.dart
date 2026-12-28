import 'dart:io';

import 'package:flutter/services.dart';

/// Cross-platform bridge for native Android system controls matching MX Player:
/// hardware brightness, keep-screen-on wakelock, Picture-in-Picture, and storage permission.
class NativeSystemControls {
  NativeSystemControls._();

  static const MethodChannel _channel =
      MethodChannel('com.velaplayer.app/system_controls');

  static bool get _isAndroid => Platform.isAndroid;

  static Future<double> getBrightness() async {
    if (!_isAndroid) return 0.7;
    try {
      final res = await _channel.invokeMethod<double>('getBrightness');
      return (res ?? 0.7).clamp(0.0, 1.0);
    } on MissingPluginException {
      return 0.7;
    } on PlatformException {
      return 0.7;
    }
  }

  static Future<bool> setBrightness(double value) async {
    if (!_isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>(
        'setBrightness',
        {'value': value < 0 ? -1.0 : value.clamp(0.01, 1.0)},
      );
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> setKeepScreenOn(bool enabled) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'enabled': enabled});
    } on MissingPluginException {
      // Safe no-op in tests or unsupported platforms
    } on PlatformException {
      // Ignore
    }
  }

  static Future<bool> enterPiP({int width = 16, int height = 9}) async {
    if (!_isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>(
        'enterPiP',
        {'width': width, 'height': height},
      );
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> hasStoragePermissions() async {
    if (!_isAndroid) return true;
    try {
      final res = await _channel.invokeMethod<bool>('hasStoragePermissions');
      return res ?? false;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> requestStoragePermissions() async {
    if (!_isAndroid) return true;
    try {
      final res = await _channel.invokeMethod<bool>('requestStoragePermissions');
      return res ?? false;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }
}
