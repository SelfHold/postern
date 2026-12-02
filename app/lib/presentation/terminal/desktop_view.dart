import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/sessions.dart';

/// A remote desktop: the picture fitted into the view, the pointer and the
/// keyboard sent to it. Keys go as physical keys, so the server's layout
/// decides the characters; while the view has focus it takes every key.
class DesktopView extends StatefulWidget {
  const DesktopView({super.key, required this.session, required this.focusNode, this.refit = false, this.onHover, this.onToggleFullscreen});

  final DesktopSession session;
  final FocusNode focusNode;

  /// Reconnect once with the view's size when the desktop is another size
  /// (entering full screen).
  final bool refit;

  /// The pointer moved to this point of the view (full screen shows its bar
  /// at the top edge).
  final ValueChanged<Offset>? onHover;

  /// Ctrl+Alt+Enter, as in FreeRDP: not sent to the server.
  final VoidCallback? onToggleFullscreen;

  @override
  State<DesktopView> createState() => _DesktopViewState();
}

class _DesktopViewState extends State<DesktopView> {
  Size _view = Size.zero;
  bool _refitted = false;

  /// While the view has focus this device's clipboard is checked for new
  /// text (Flutter tells nothing when it changes).
  Timer? _clipTimer;
  int _buttons = 0;
  Offset _last = Offset.zero;
  double _scrollY = 0, _scrollX = 0;

  /// Pixels of scroll that make one wheel step.
  static const _step = 50.0;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_focusChanged);
    if (widget.focusNode.hasFocus) _focusChanged();
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_focusChanged);
    _clipTimer?.cancel();
    super.dispose();
  }

  void _focusChanged() {
    _clipTimer?.cancel();
    _clipTimer = null;
    if (!widget.focusNode.hasFocus) {
      _buttons = 0;
      widget.session.releaseAll();
      return;
    }
    widget.session.syncClipboard();
    _clipTimer = Timer.periodic(const Duration(seconds: 1), (_) => widget.session.syncClipboard());
  }

  /// Where the picture is in the view: scale and top-left corner.
  (double, Offset) get _fit {
    final s = widget.session;
    if (s.width == 0 || s.height == 0 || _view.isEmpty) return (1, Offset.zero);
    // Fitted, never larger than the desktop itself.
    final k = math.min(1.0, math.min(_view.width / s.width, _view.height / s.height));
    return (k, Offset((_view.width - s.width * k) / 2, (_view.height - s.height * k) / 2));
  }

  (int, int) _toDesktop(Offset local) {
    final (k, at) = _fit;
    final p = (local - at) / k;
    return (p.dx.round(), p.dy.round());
  }

  void _pointer(Offset local, int buttons, {int wheel = 0, int hwheel = 0}) {
    _last = local;
    final (x, y) = _toDesktop(local);
    widget.session.pointer(x, y, buttons, wheel: wheel, hwheel: hwheel);
  }

  void _scroll(PointerScrollEvent e) {
    _scrollY += e.scrollDelta.dy;
    _scrollX += e.scrollDelta.dx;
    final wy = (_scrollY / _step).truncate(), wx = (_scrollX / _step).truncate();
    // A mouse wheel notch is a step even when it scrolls less.
    final y = wy != 0 ? wy : (e.scrollDelta.dy.abs() >= 1 && e.kind == PointerDeviceKind.mouse ? e.scrollDelta.dy.sign.toInt() : 0);
    final x = wx != 0 ? wx : (e.scrollDelta.dx.abs() >= 1 && e.kind == PointerDeviceKind.mouse ? e.scrollDelta.dx.sign.toInt() : 0);
    if (y != 0) _scrollY = 0;
    if (x != 0) _scrollX = 0;
    if (x != 0 || y != 0) _pointer(e.localPosition, _buttons, wheel: -y, hwheel: x);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final usage = e.physicalKey.usbHidUsage;
    final kb = HardwareKeyboard.instance;
    if (widget.onToggleFullscreen != null &&
        (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) &&
        kb.isControlPressed &&
        kb.isAltPressed) {
      if (e is KeyDownEvent) {
        widget.session.releaseAll();
        widget.onToggleFullscreen!();
      }
      return KeyEventResult.handled;
    }
    switch (e) {
      case KeyDownEvent() || KeyRepeatEvent():
        widget.session.key(usage, true);
      case KeyUpEvent():
        widget.session.key(usage, false);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return LayoutBuilder(
      builder: (context, box) {
        _view = box.biggest;
        if (!s.started && !_view.isEmpty) {
          s.requested = _view;
          _refitted = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!s.started) s.start();
          });
        } else if (widget.refit && !_refitted && s.status == SessionStatus.open && !_view.isEmpty) {
          _refitted = true;
          // Odd widths are rounded down by the core.
          if ((s.width - _view.width).abs() > 2 || (s.height - _view.height).abs() > 2) {
            final size = _view;
            WidgetsBinding.instance.addPostFrameCallback((_) => s.resizeTo(size));
          }
        }
        return Focus(
          focusNode: widget.focusNode,
          autofocus: true,
          onKeyEvent: _key,
          child: Listener(
            onPointerDown: (e) {
              widget.focusNode.requestFocus();
              _buttons = e.buttons;
              _pointer(e.localPosition, e.buttons);
            },
            onPointerMove: (e) {
              _buttons = e.buttons;
              _pointer(e.localPosition, e.buttons);
            },
            onPointerHover: (e) {
              widget.onHover?.call(e.localPosition);
              _pointer(e.localPosition, 0);
            },
            onPointerUp: (e) {
              _buttons = e.buttons;
              _pointer(e.localPosition, e.buttons);
            },
            onPointerCancel: (_) {
              _buttons = 0;
              _pointer(_last, 0);
            },
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) _scroll(e);
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.basic,
              child: ValueListenableBuilder(
                valueListenable: s.image,
                builder: (context, img, _) {
                  if (img == null) return const SizedBox.expand();
                  final (k, at) = _fit;
                  return Stack(
                    children: [
                      Positioned(
                        left: at.dx,
                        top: at.dy,
                        width: s.width * k,
                        height: s.height * k,
                        child: RawImage(image: img, fit: BoxFit.fill, filterQuality: k < 1 ? FilterQuality.medium : FilterQuality.none),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
