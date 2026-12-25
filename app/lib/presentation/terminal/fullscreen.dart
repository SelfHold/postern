import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

import '../../core/desktop/desktop_window.dart';
import '../../core/i18n.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/typography.dart';
import '../../data/core.dart';
import '../../data/sessions.dart';
import '../common/hm.dart';
import '../hosts/trust.dart';
import 'desktop_view.dart';

/// Shows [s] alone in a full-screen window.
Future<void> enterFullscreen(DesktopSession s) async {
  sessions.fullscreen.value = s;
  await DesktopWindow.instance.setFullScreen(true);
  Toasts.show(
    tr('Full screen', 'Полный экран'),
    detail: tr('Ctrl+Alt+Enter or the top edge of the screen to leave.', 'Выход — Ctrl+Alt+Enter или верхний край экрана.'),
  );
}

/// Back to the window with tabs.
Future<void> exitFullscreen() async {
  sessions.fullscreen.value = null;
  await DesktopWindow.instance.setFullScreen(false);
}

Future<void> toggleFullscreen(DesktopSession s) => sessions.fullscreen.value == s ? exitFullscreen() : enterFullscreen(s);

/// From the full-screen bar to another open session: a desktop takes the
/// screen in place of the current one, a terminal brings the window back
/// with its tab selected.
Future<void> switchFullscreen(Session s) async {
  final i = sessions.list.indexOf(s);
  if (i < 0) return;
  sessions.select(i);
  if (s is DesktopSession) {
    sessions.fullscreen.value = s;
  } else {
    await exitFullscreen();
  }
}

/// The desktop on the whole screen. A bar slides in when the pointer
/// touches the top edge (and stays while the session is not open).
class FullscreenDesktop extends StatefulWidget {
  const FullscreenDesktop({super.key, required this.session});

  final DesktopSession session;

  @override
  State<FullscreenDesktop> createState() => _FullscreenDesktopState();
}

class _FullscreenDesktopState extends State<FullscreenDesktop> {
  /// The other open sessions, one chip each, after a divider.
  List<Widget> _others(Session current) {
    final others = [
      for (final o in sessions.list)
        if (o != current) o,
    ];
    if (others.isEmpty) return const [];
    return [
      const SizedBox(width: 12),
      Container(width: 1, height: 18, color: HmColors.border),
      const SizedBox(width: 12),
      Flexible(
        child: ConstrainedBox(
          // Room stays for the title and the buttons on a narrow screen.
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, o) in others.indexed) ...[if (i > 0) const SizedBox(width: 8), _SessionChip(session: o, onTap: () => switchFullscreen(o))],
              ],
            ),
          ),
        ),
      ),
    ];
  }

  final _focus = FocusNode();
  bool _bar = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Height of the strip at the top that brings the bar: the gap above it.
  /// Wider than a pixel or two, as with a fractional scale (GTK3 rounds 1.25
  /// up to 2) the pointer pressed against the edge may not be reported at 0.
  static const _edge = 8.0;

  void _hover(Offset p) {
    // Shown at the top edge; hidden once the pointer is well below the bar.
    if (p.dy <= _edge && !_bar) {
      setState(() => _bar = true);
    } else if (p.dy > 80 && _bar && widget.session.status == SessionStatus.open) {
      setState(() => _bar = false);
    }
  }

  /// The pointer may leave the window through the top before a hover that
  /// close to the edge is reported.
  void _left(PointerExitEvent e) {
    if (e.localPosition.dy <= _edge && !_bar) setState(() => _bar = true);
  }

  Future<void> _reconnect() async {
    final s = widget.session;
    if (s.hostKeyProblem) {
      final h = core.host(s.hostId);
      if (h == null || !await ensureTrusted(context, h)) return;
    }
    s.start();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    // This view replaces the shell and its Scaffold: the Material gives the
    // bar's text its style (without it Flutter underlines text in yellow).
    return Material(
      type: MaterialType.transparency,
      child: ColoredBox(
        color: HmColors.bg,
        child: ListenableBuilder(
          // The bar lists the other sessions too: [sessions] relays every
          // session's changes and the list's own.
          listenable: Listenable.merge([s, sessions]),
          builder: (context, _) {
            final open = s.status == SessionStatus.open;
            return Stack(
              children: [
                Positioned.fill(
                  child: MouseRegion(
                    opaque: false,
                    onExit: _left,
                    child: DesktopView(session: s, focusNode: _focus, refit: true, onHover: _hover, onToggleFullscreen: exitFullscreen),
                  ),
                ),
                if (_bar || !open)
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: MouseRegion(
                        onExit: (_) {
                          if (open) setState(() => _bar = false);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: HmColors.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: HmColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              HmDot(ok: open),
                              const SizedBox(width: 8),
                              Text(s.title, style: HmText.nav),
                              if (!open) ...[
                                const SizedBox(width: 12),
                                s.status == SessionStatus.connecting
                                    ? HmBadge(tr('connecting…', 'подключение…'), tone: HmTone.info)
                                    : HmButton(tr('Reconnect', 'Переподключить'), icon: Icons.refresh, small: true, onPressed: _reconnect),
                              ],
                              ..._others(s),
                              const SizedBox(width: 12),
                              HmButton(tr('Exit full screen', 'Выйти из полного экрана'), icon: Icons.fullscreen_exit, small: true, onPressed: exitFullscreen),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (s.status == SessionStatus.closed && s.error != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: HmBanner(tr('Session closed: ${s.error}', 'Сеанс закрыт: ${s.error}'), tone: HmTone.error),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Another open session in the full-screen bar: the tab chip's look
/// (dot, desktop icon, title), without its actions.
class _SessionChip extends StatefulWidget {
  const _SessionChip({required this.session, required this.onTap});

  final Session session;
  final VoidCallback onTap;

  @override
  State<_SessionChip> createState() => _SessionChipState();
}

class _SessionChipState extends State<_SessionChip> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final color = _hot ? HmColors.accent : HmColors.muted;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hot = true),
      onExit: (_) => setState(() => _hot = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: HmColors.tint(HmColors.accent, _hot ? 0.10 : 0.0),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: HmColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HmDot(ok: s.status == SessionStatus.open),
              const SizedBox(width: 8),
              Icon(s is DesktopSession ? Icons.desktop_windows_outlined : Icons.terminal, size: 14, color: color),
              const SizedBox(width: 6),
              Text(s.title, style: HmText.nav.copyWith(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
