import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../../core/desktop/primary_selection.dart';
import '../../core/i18n.dart';
import '../common/hm.dart';

/// The terminal view with the mouse and keys of a Linux terminal: the right
/// button opens a menu, selecting text fills the PRIMARY selection, the
/// middle button pastes it. Shift keeps the mouse from the remote program,
/// and Shift+click extends the selection. Dragging past the top or bottom
/// edge scrolls the view.
class TerminalPane extends StatefulWidget {
  const TerminalPane(this.terminal, {super.key, required this.focusNode, required this.theme, required this.textStyle, this.readOnly = false});

  final Terminal terminal;
  final FocusNode focusNode;
  final TerminalTheme theme;
  final TerminalStyle textStyle;
  final bool readOnly;

  @override
  State<TerminalPane> createState() => _TerminalPaneState();
}

class _TerminalPaneState extends State<TerminalPane> {
  final _controller = TerminalController();
  final _scroll = ScrollController();
  final _view = GlobalKey<TerminalViewState>();
  int _buttons = 0;

  // A mouse selection this pane drives: xterm counts a drag from a point on
  // the screen and resets the selection on a click, so while [_owning] its
  // changes are overridden with [_base]..[_extent], both in buffer cells.
  Offset? _down;
  CellOffset? _base;
  CellOffset? _extent;
  Offset _pointer = Offset.zero;
  bool _owning = false;
  bool _applying = false;
  Timer? _autoScroll;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_keepOwned);
  }

  @override
  void dispose() {
    _autoScroll?.cancel();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _selected {
    final sel = _controller.selection;
    return sel == null ? '' : widget.terminal.buffer.getText(sel);
  }

  Future<void> _copy() async {
    final text = _selected;
    if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _paste() async => _insert((await Clipboard.getData(Clipboard.kTextPlain))?.text);

  Future<void> _pastePrimary() async => _insert(await PrimarySelection.get());

  void _insert(String? text) {
    if (mounted && !widget.readOnly && text != null && text.isNotEmpty) widget.terminal.paste(text);
  }

  void _selectAll() {
    final b = widget.terminal.buffer;
    var last = b.height - 1;
    while (last > 0 && b.lines[last].getText().trim().isEmpty) {
      last--;
    }
    _controller.setSelection(b.createAnchor(0, 0), b.createAnchor(b.viewWidth, last), mode: SelectionMode.line);
    _publish();
  }

  void _publish() {
    final text = _selected;
    if (text.isNotEmpty) unawaited(PrimarySelection.set(text));
  }

  void _pointerDown(PointerDownEvent e) {
    _buttons = e.buttons;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    _controller.setSuspendPointerInput(shift);
    _stopOwning();
    if (e.kind != PointerDeviceKind.mouse || e.buttons != kPrimaryButton) return;
    final at = _cellAt(e.position);
    if (at == null) return;
    _down = e.position;
    _pointer = e.position;
    _base = at;
    final sel = _controller.selection;
    if (shift && sel != null) {
      // Like xterm: keep the end of the selection farther from the click.
      final last = sel.end.x > 0 ? CellOffset(sel.end.x - 1, sel.end.y) : sel.end;
      _base = _index(at) - _index(sel.begin) >= _index(last) - _index(at) ? sel.begin : last;
      _extent = at;
      _owning = true;
      _apply();
    }
  }

  void _pointerMove(PointerMoveEvent e) {
    final down = _down;
    if (down == null || e.buttons != kPrimaryButton) return;
    _pointer = e.position;
    if (!_owning && (e.position - down).distance <= kPrecisePointerPanSlop) return;
    _owning = true;
    _track();
  }

  void _pointerUp(PointerUpEvent e) {
    final primary = _buttons == kPrimaryButton;
    _autoScroll?.cancel();
    _autoScroll = null;
    // The gesture recognizers see the event after this listener.
    scheduleMicrotask(() {
      if (!mounted) return;
      _stopOwning();
      if (primary) _publish();
    });
  }

  void _stopOwning() {
    _autoScroll?.cancel();
    _autoScroll = null;
    _owning = false;
    _down = _base = _extent = null;
  }

  int _index(CellOffset c) => c.y * (widget.terminal.viewWidth + 1) + c.x;

  CellOffset? _cellAt(Offset global) {
    final render = _view.currentState?.renderTerminal;
    return render?.getCellOffset(render.globalToLocal(global));
  }

  /// Moves the extent to the pointer and scrolls while it is past an edge.
  void _track() {
    final render = _view.currentState?.renderTerminal;
    if (render == null || !_scroll.hasClients) return;
    final local = render.globalToLocal(_pointer);
    final height = render.size.height;
    final line = render.lineHeight;
    final past = local.dy < 0 ? local.dy : (local.dy > height ? local.dy - height : 0.0);
    if (past != 0) {
      final pos = _scroll.position;
      final step = past.sign * line * (1 + past.abs() ~/ line).clamp(1, 10);
      final to = (pos.pixels + step).clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if (to != pos.pixels) _scroll.jumpTo(to);
      _autoScroll ??= Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (mounted && _owning) _track();
      });
    } else {
      _autoScroll?.cancel();
      _autoScroll = null;
    }
    _extent = render.getCellOffset(Offset(local.dx, local.dy.clamp(0, height - 1)));
    _apply();
  }

  void _apply() {
    final base = _base, extent = _extent;
    if (base == null || extent == null) return;
    final forward = _index(extent) >= _index(base);
    final from = forward ? base : CellOffset(base.x + 1, base.y);
    final to = forward ? CellOffset(extent.x + 1, extent.y) : extent;
    final b = widget.terminal.buffer;
    _applying = true;
    try {
      _controller.setSelection(b.createAnchorFromOffset(from), b.createAnchorFromOffset(to), mode: SelectionMode.line);
    } finally {
      _applying = false;
    }
  }

  void _keepOwned() {
    if (_owning && !_applying) _apply();
  }

  // xterm reports the middle button here too.
  void _secondaryDown(TapDownDetails d, CellOffset _) {
    if (_buttons == kMiddleMouseButton) {
      widget.focusNode.requestFocus();
      _pastePrimary();
    } else {
      _menu(d.globalPosition);
    }
  }

  Future<void> _menu(Offset at) async {
    final action = await showContextMenu<VoidCallback>(
      context,
      title: tr('Terminal', 'Терминал'),
      position: at,
      items: [
        HmMenuItem(value: _copy, label: tr('Copy', 'Копировать'), hint: 'Ctrl+Shift+C', enabled: _selected.isNotEmpty),
        HmMenuItem(value: _paste, label: tr('Paste', 'Вставить'), hint: 'Ctrl+Shift+V', enabled: !widget.readOnly),
        HmMenuItem(value: _selectAll, label: tr('Select all', 'Выделить всё'), hint: 'Ctrl+Shift+A'),
      ],
    );
    if (!mounted) return;
    action?.call();
    widget.focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _pointerDown,
    onPointerMove: _pointerMove,
    onPointerUp: _pointerUp,
    onPointerCancel: (_) => _stopOwning(),
    child: TerminalView(
      widget.terminal,
      key: _view,
      controller: _controller,
      scrollController: _scroll,
      focusNode: widget.focusNode,
      autofocus: true,
      theme: widget.theme,
      padding: const EdgeInsets.all(8),
      textStyle: widget.textStyle,
      readOnly: widget.readOnly,
      onSecondaryTapDown: _secondaryDown,
      // Replaces xterm's defaults, which take Ctrl+V and Ctrl+A from the shell.
      shortcuts: {
        const SingleActivator(LogicalKeyboardKey.keyC, control: true, shift: true): VoidCallbackIntent(_copy),
        const SingleActivator(LogicalKeyboardKey.keyV, control: true, shift: true): VoidCallbackIntent(_paste),
        const SingleActivator(LogicalKeyboardKey.keyA, control: true, shift: true): VoidCallbackIntent(_selectAll),
        const SingleActivator(LogicalKeyboardKey.insert, control: true): VoidCallbackIntent(_copy),
        const SingleActivator(LogicalKeyboardKey.insert, shift: true): VoidCallbackIntent(_pastePrimary),
      },
    ),
  );
}
