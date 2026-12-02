import 'package:flutter/services.dart';

/// What the clipboard holds.
typedef ClipboardKinds = ({bool text, bool image});

/// The clipboard beyond text, which Flutter's Clipboard does not cover:
/// images (PNG) and a counter that changes whenever the clipboard does.
/// Served by app/linux/runner/my_application.cc; elsewhere every call
/// answers null.
class ClipboardImage {
  static const _channel = MethodChannel('dev.selfhold.postern/clipboard');

  /// A number that changes when the clipboard changes (null: unknown).
  static Future<int?> serial() => _call<int>('serial');

  static Future<ClipboardKinds?> kinds() async {
    final m = await _call<Map<Object?, Object?>>('kinds');
    if (m == null) return null;
    return (text: m['text'] == true, image: m['image'] == true);
  }

  /// The image on the clipboard as PNG, or null.
  static Future<Uint8List?> get() => _call<Uint8List>('getImage');

  /// Puts an image (PNG) on the clipboard.
  static Future<void> set(Uint8List png) async => _call<void>('setImage', png);

  static Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
