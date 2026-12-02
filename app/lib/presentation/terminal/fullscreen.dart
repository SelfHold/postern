import 'package:flutter/material.dart';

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

/// The desktop on the whole screen. A bar slides in when the pointer
/// touches the top edge (and stays while the session is not open).
class FullscreenDesktop extends StatefulWidget {
  const FullscreenDesktop({super.key, required this.session});

  final DesktopSession session;

  @override
  State<FullscreenDesktop> createState() => _FullscreenDesktopState();
}

class _FullscreenDesktopState extends State<FullscreenDesktop> {
  final _focus = FocusNode();
  bool _bar = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _hover(Offset p) {
    // Shown at the very top edge; hidden once the pointer is well below the bar.
    if (p.dy <= 2 && !_bar) {
      setState(() => _bar = true);
    } else if (p.dy > 80 && _bar && widget.session.status == SessionStatus.open) {
      setState(() => _bar = false);
    }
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
    return ColoredBox(
      color: HmColors.bg,
      child: ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final open = s.status == SessionStatus.open;
          return Stack(
            children: [
              Positioned.fill(
                child: DesktopView(session: s, focusNode: _focus, refit: true, onHover: _hover, onToggleFullscreen: exitFullscreen),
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
    );
  }
}
