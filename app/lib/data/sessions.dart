import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:grpc/grpc.dart';
import 'package:xterm/xterm.dart';

import '../core/desktop/clipboard_image.dart';
import '../core/i18n.dart';
import 'core.dart';
import 'rpc/gen/postern.pbgrpc.dart' as pb;

enum SessionStatus { connecting, open, closed }

/// One tab: a terminal or a remote desktop. It lives while its tab is
/// open, across screen switches.
sealed class Session extends ChangeNotifier {
  Session(this.hostId, this.title);

  static int _seq = 0;
  final int id = ++_seq;
  String hostId;
  final String title;

  SessionStatus status = SessionStatus.connecting;
  String? error;
  bool hostKeyProblem = false;

  /// Opens (or re-opens) the session.
  void start();

  void _fail(Object e) {
    hostKeyProblem = isHostKeyError(e);
    _end(errorText(e));
  }

  void _end(String? why);
}

/// A terminal: an xterm buffer and the Shell stream behind it.
class TerminalSession extends Session {
  TerminalSession(super.hostId, super.title) {
    terminal.onOutput = (data) => _send(pb.ShellIn(data: utf8.encode(data)));
    terminal.onResize = (w, h, _, _) => _send(
      pb.ShellIn(
        resize: pb.ShellIn_Resize(cols: w, rows: h),
      ),
    );
    start();
  }

  final terminal = Terminal(maxLines: 10000);

  StreamController<pb.ShellIn>? _out;
  ResponseStream<pb.ShellOut>? _in;
  StreamSubscription<pb.ShellOut>? _sub;

  void _send(pb.ShellIn m) {
    if (status == SessionStatus.open) _out?.add(m);
  }

  @override
  void start() {
    _closeStreams();
    status = SessionStatus.connecting;
    error = null;
    hostKeyProblem = false;
    notifyListeners();
    final out = StreamController<pb.ShellIn>();
    _out = out;
    out.add(
      pb.ShellIn(
        open: pb.ShellIn_Open(hostId: hostId, cols: terminal.viewWidth, rows: terminal.viewHeight),
      ),
    );
    final decoder = const Utf8Decoder(allowMalformed: true).startChunkedConversion(_TerminalSink(terminal));
    try {
      _in = core.api.shell(out.stream);
    } catch (e) {
      _fail(e);
      return;
    }
    _sub = _in!.listen(
      (m) {
        if (m.hasOpened()) {
          status = SessionStatus.open;
          notifyListeners();
          // The view may have been laid out before the shell was open.
          out.add(
            pb.ShellIn(
              resize: pb.ShellIn_Resize(cols: terminal.viewWidth, rows: terminal.viewHeight),
            ),
          );
        } else if (m.hasData()) {
          decoder.add(m.data);
        } else if (m.hasClosed()) {
          _end(m.closed.isEmpty ? null : m.closed);
        }
      },
      onError: _fail,
      onDone: () {
        if (status != SessionStatus.closed) _end(null);
      },
    );
  }

  @override
  void _end(String? why) {
    status = SessionStatus.closed;
    error = why;
    terminal.write('\r\n\x1b[2m${tr('[session closed]', '[сеанс закрыт]')}${why == null ? '' : ' $why'}\x1b[0m\r\n');
    _closeStreams();
    notifyListeners();
  }

  void _closeStreams() {
    _sub?.cancel();
    _sub = null;
    _out?.close();
    _out = null;
    _in = null;
  }

  @override
  void dispose() {
    _closeStreams();
    super.dispose();
  }
}

class _TerminalSink implements Sink<String> {
  _TerminalSink(this.t);
  final Terminal t;

  @override
  void add(String data) => t.write(data);

  @override
  void close() {}
}

/// A remote desktop: the core sends changed rectangles of the screen
/// (BGRA), this keeps the whole picture and turns it into an image once
/// per batch of changes. Input goes back as pointer and key messages.
class DesktopSession extends Session {
  DesktopSession(super.hostId, super.title);

  /// The desktop size in pixels (0 until opened).
  int width = 0, height = 0;

  /// The latest picture of the desktop.
  final image = ValueNotifier<ui.Image?>(null);

  /// The size asked for: the view's, set before the first [start].
  ui.Size? requested;

  /// Whether [start] ran: the view starts the session once it knows its size.
  bool started = false;

  Uint8List? _pixels;
  bool _decoding = false, _dirty = false;
  StreamController<pb.DesktopIn>? _out;
  StreamSubscription<pb.DesktopOut>? _sub;

  void _send(pb.DesktopIn m) {
    if (status == SessionStatus.open) _out?.add(m);
  }

  /// The pointer at (x, y) on the desktop with [buttons] held (bit 0 left,
  /// 1 right, 2 middle, 3 back, 4 forward: Flutter's own bits); wheel
  /// steps are + up / right.
  void pointer(int x, int y, int buttons, {int wheel = 0, int hwheel = 0}) => _send(
    pb.DesktopIn(
      pointer: pb.DesktopIn_Pointer(x: x, y: y, buttons: buttons, wheel: wheel, hwheel: hwheel),
    ),
  );

  /// A physical key by its USB HID usage.
  void key(int usage, bool down) => _send(
    pb.DesktopIn(
      key: pb.DesktopIn_Key(usage: usage, down: down),
    ),
  );

  /// Asks for a desktop of [size]: an open session reconnects with it (the
  /// server keeps the user's session, so programs stay as they were).
  void resizeTo(ui.Size size) {
    requested = size;
    if (started) start();
  }

  /// The clipboard text both sides last agreed on, so a copy is not sent
  /// back where it came from.
  String? _clip;

  /// The clipboard's change counter when it was last read (null: read it).
  int? _serial;
  bool _syncing = false;

  /// Counts what came from the server. A read of the local clipboard that
  /// a server copy overtook holds the older text: sent, it would put that
  /// back on the server.
  int _fromServerCount = 0;

  /// Offers this device's clipboard (text, or else an image) to the server
  /// when it changed. The core drops an image it already has (one that came
  /// from the server), so nothing goes round in circles.
  Future<void> syncClipboard() async {
    if (status != SessionStatus.open || _syncing) return;
    _syncing = true;
    final count = _fromServerCount;
    try {
      final serial = await ClipboardImage.serial();
      if (serial != null && serial == _serial) return;
      final kinds = await ClipboardImage.kinds();
      if (kinds != null && !kinds.text && kinds.image) {
        final png = await ClipboardImage.get();
        if (png == null || status != SessionStatus.open || count != _fromServerCount) return;
        _serial = serial;
        _clip = null;
        _send(pb.DesktopIn(clipboardPng: png));
        return;
      }
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (status != SessionStatus.open || count != _fromServerCount) return;
      _serial = serial;
      if (text == null || text == _clip) return;
      _clip = text;
      _send(pb.DesktopIn(clipboard: text));
    } catch (_) {
      // The clipboard could not be read now; the next check tries again.
    } finally {
      _syncing = false;
    }
  }

  Future<void> _fromServer(String text) async {
    _fromServerCount++;
    _clip = text;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {}
  }

  Future<void> _imageFromServer(List<int> png) async {
    _fromServerCount++;
    _clip = null;
    await ClipboardImage.set(Uint8List.fromList(png));
  }

  /// Lifts every key and button (the view lost focus).
  void releaseAll() => _send(pb.DesktopIn(releaseAll: true));

  @override
  void start() {
    started = true;
    _closeStreams();
    status = SessionStatus.connecting;
    error = null;
    hostKeyProblem = false;
    notifyListeners();
    final out = StreamController<pb.DesktopIn>();
    _out = out;
    final size = requested ?? const ui.Size(1280, 800);
    out.add(
      pb.DesktopIn(
        open: pb.DesktopIn_Open(hostId: hostId, width: size.width.round(), height: size.height.round()),
      ),
    );
    final ResponseStream<pb.DesktopOut> stream;
    try {
      stream = core.api.desktop(out.stream);
    } catch (e) {
      _fail(e);
      return;
    }
    _sub = stream.listen(
      (m) {
        if (m.hasOpened()) {
          _resize(m.opened.width, m.opened.height);
          status = SessionStatus.open;
          _clip = null; // a new connection has an empty clipboard
          _serial = null;
          notifyListeners();
          syncClipboard();
        } else if (m.hasResized()) {
          _resize(m.resized.width, m.resized.height);
          notifyListeners();
        } else if (m.hasFrame()) {
          _apply(m.frame);
        } else if (m.hasClipboardPng()) {
          _imageFromServer(m.clipboardPng);
        } else if (m.hasClipboard()) {
          _fromServer(m.clipboard);
        } else if (m.hasClosed()) {
          _end(m.closed.isEmpty ? null : m.closed);
        }
      },
      onError: _fail,
      onDone: () {
        if (status != SessionStatus.closed) _end(null);
      },
    );
  }

  void _resize(int w, int h) {
    width = w;
    height = h;
    _pixels = Uint8List(w * h * 4);
  }

  void _apply(pb.Frame f) {
    final px = _pixels;
    if (px == null) return;
    final stride = width * 4;
    for (final r in f.rects) {
      if (r.x + r.width > width || r.y + r.height > height) continue;
      final row = r.width * 4;
      for (var y = 0; y < r.height; y++) {
        final at = (r.y + y) * stride + r.x * 4;
        px.setRange(at, at + row, r.pixels, y * row);
      }
    }
    _dirty = true;
    _decode();
  }

  /// Makes an image of the picture; changes that arrive meanwhile wait for
  /// the next one.
  void _decode() {
    final px = _pixels;
    if (_decoding || !_dirty || px == null) return;
    _decoding = true;
    _dirty = false;
    final w = width, h = height;
    ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.bgra8888, (img) {
      _decoding = false;
      if (status == SessionStatus.closed && image.value == null) {
        img.dispose();
        return;
      }
      final old = image.value;
      image.value = img;
      old?.dispose();
      _decode();
    });
  }

  @override
  void _end(String? why) {
    status = SessionStatus.closed;
    error = why;
    _closeStreams();
    notifyListeners();
  }

  void _closeStreams() {
    _sub?.cancel();
    _sub = null;
    _out?.close();
    _out = null;
  }

  @override
  void dispose() {
    _closeStreams();
    image.value?.dispose();
    image.dispose();
    super.dispose();
  }
}

/// The open tabs.
class Sessions extends ChangeNotifier {
  final List<Session> list = [];
  int active = 0;

  /// The desktop shown full screen, alone in the window (null = none).
  final fullscreen = ValueNotifier<DesktopSession?>(null);

  Session? get current => list.isEmpty ? null : list[active.clamp(0, list.length - 1)];

  Sessions() {
    core.rekeys.stream.listen((r) {
      for (final s in list) {
        if (s.hostId == r.$1) s.hostId = r.$2;
      }
    });
  }

  /// A terminal to an SSH host, a desktop of an RDP host.
  Session open(pb.Host h) => _add(h.protocol == pb.Host_Protocol.RDP ? DesktopSession(h.id, h.name) : TerminalSession(h.id, h.name));

  Session _add(Session s) {
    s.addListener(notifyListeners);
    list.add(s);
    active = list.length - 1;
    notifyListeners();
    return s;
  }

  void select(int i) {
    active = i;
    notifyListeners();
  }

  void close(Session s) {
    final i = list.indexOf(s);
    if (i < 0) return;
    list.removeAt(i);
    if (fullscreen.value == s) fullscreen.value = null;
    s.dispose();
    if (active >= list.length) active = list.length - 1;
    if (active < 0) active = 0;
    notifyListeners();
  }
}

final sessions = Sessions();
