import 'package:flutter/services.dart';

/// The PRIMARY selection of X11 and Wayland: filled by selecting text, pasted
/// with the middle button. Served by app/linux/runner/my_application.cc;
/// other platforms have none, and there both calls do nothing.
class PrimarySelection {
  static const channel = MethodChannel('dev.selfhold.postern/primary_selection');

  static Future<void> set(String text) async {
    try {
      await channel.invokeMethod<void>('set', text);
    } on MissingPluginException {
      // No PRIMARY selection here.
    }
  }

  static Future<String?> get() async {
    try {
      return await channel.invokeMethod<String>('get');
    } on MissingPluginException {
      return null;
    }
  }
}
