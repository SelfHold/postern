import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/config/app_config.dart';
import '../../core/desktop/desktop_window.dart';
import '../../core/i18n.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/layout.dart';
import '../../core/theme/typography.dart';
import '../../data/core.dart';
import '../../data/sessions.dart';
import '../common/hm.dart';
import '../files/files_screen.dart';
import '../settings/settings_dialog.dart';
import '../hosts/hosts_screen.dart';
import '../sync/sync_screen.dart';
import '../terminal/fullscreen.dart';
import '../terminal/terminal_screen.dart';

enum Section { hosts, terminal, files, sync }

extension on Section {
  String get label => switch (this) {
    Section.hosts => tr('Hosts', 'Хосты'),
    Section.terminal => tr('Terminal', 'Терминал'),
    Section.files => tr('Files', 'Файлы'),
    Section.sync => 'Shard',
  };

  IconData get icon => switch (this) {
    Section.hosts => Icons.dns_outlined,
    Section.terminal => Icons.terminal,
    Section.files => Icons.folder_copy_outlined,
    Section.sync => Icons.cloud_sync_outlined,
  };
}

/// The page shell (desktop and phone layouts): header, canvas and footer
/// on desktops, a header and a tab bar on phones.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initial = Section.hosts});

  final Section initial;

  static _AppShellState? _of(BuildContext c) => c.findAncestorStateOfType<_AppShellState>();

  /// Opens a section.
  static void go(BuildContext context, Section s) => _of(context)?._go(s);

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late Section _section = widget.initial;

  void _go(Section s) {
    if (s != _section) HapticFeedback.selectionClick();
    setState(() => _section = s);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: sessions.fullscreen,
    // A desktop in full screen is alone in the window; the shell's state
    // (section, tabs) stays as it was.
    builder: (context, fs, shell) => fs != null && core.conn == Conn.ready ? FullscreenDesktop(key: ValueKey(fs.id), session: fs) : shell!,
    child: _shell(context),
  );

  Widget _shell(BuildContext context) {
    final hm = Hm.of(context);
    return ListenableBuilder(
      listenable: core,
      builder: (context, _) {
        final Widget page = switch (core.conn) {
          Conn.ready => switch (_section) {
            Section.hosts => const HostsScreen(),
            Section.terminal => const TerminalScreen(),
            Section.files => const FilesScreen(),
            Section.sync => const SyncScreen(),
          },
          _ when core.state != null && core.conn == Conn.connecting => const HmLoading(),
          Conn.connecting => const HmLoading(),
          Conn.failed => _CoreDown(error: core.error),
        };
        final body = Stack(
          children: [
            const Positioned.fill(child: _GridBackground()),
            Positioned.fill(
              child: KeyedSubtree(key: ValueKey(_section), child: page),
            ),
          ],
        );
        if (hm.mobile) {
          return Scaffold(
            backgroundColor: HmColors.bg,
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  const _MobileHeader(),
                  Expanded(child: body),
                ],
              ),
            ),
            bottomNavigationBar: DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: HmColors.border)),
              ),
              child: NavigationBar(
                selectedIndex: _section.index,
                onDestinationSelected: (i) => _go(Section.values[i]),
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                destinations: [for (final s in Section.values) NavigationDestination(icon: Icon(s.icon), label: s.label, tooltip: '')],
              ),
            ),
          );
        }
        return Scaffold(
          backgroundColor: HmColors.bezel,
          body: Container(
            margin: const EdgeInsets.all(8), // viewport bezel
            color: HmColors.bg,
            child: Column(
              children: [
                _Header(section: _section, onGo: _go),
                Expanded(child: body),
                const _Footer(),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CoreDown extends StatelessWidget {
  const _CoreDown({this.error});

  final String? error;

  @override
  Widget build(BuildContext context) => HmPage(
    children: [
      HmEmptyState(
        error ?? tr('No connection to the core', 'Нет связи с ядром'),
        icon: Icons.power_off_outlined,
        action: HmButton(tr('Retry', 'Повторить'), icon: Icons.refresh, onPressed: core.connect),
      ),
    ],
  );
}

class _GridBackground extends StatelessWidget {
  const _GridBackground();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: RepaintBoundary(child: CustomPaint(painter: _GridPainter())),
  );
}

/// Fixed 40 px cyan grid at 3 %; it does not scroll with content.
class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = HmColors.tint(HmColors.accent, HmColors.subtle)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 40) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

final _headerGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [HmColors.tint(HmColors.accent, 0.04), HmColors.tint(HmColors.accent, 0)],
);

/// Desktop header: the logo, then the button groups of manifest § 5.1 —
/// screens (nav links), settings (one icon button: there is no sign-in, so
/// no identity anchors) and the window buttons — with a separator between
/// them. Postern has no header actions.
class _Header extends StatelessWidget {
  const _Header({required this.section, required this.onGo});

  final Section section;
  final ValueChanged<Section> onGo;

  @override
  Widget build(BuildContext context) => _TitleBar(
    child: Container(
      padding: const EdgeInsets.fromLTRB(32, 14, 12, 14),
      decoration: BoxDecoration(
        gradient: _headerGradient,
        border: const Border(bottom: BorderSide(color: HmColors.border)),
      ),
      child: Row(
        children: [
          Text('Postern', style: HmText.logo),
          const Spacer(),
          for (final (i, s) in Section.values.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            ListenableBuilder(
              listenable: sessions,
              builder: (context, _) =>
                  _NavLink(icon: s.icon, label: s.label, active: section == s, count: s == Section.terminal ? sessions.list.length : 0, onTap: () => onGo(s)),
            ),
          ],
          const _HeaderSeparator(),
          const _SettingsButton(),
          if (DesktopWindow.supported) ...[const _HeaderSeparator(), const _WindowButtons()],
        ],
      ),
    ),
  );
}

/// The 1 × 18 line between two groups of header buttons.
class _HeaderSeparator extends StatelessWidget {
  const _HeaderSeparator();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: Hm.gapXxs),
    color: HmColors.border,
  );
}

/// The header doubles as the window title bar: drag to move, double-click
/// to maximize.
class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DesktopWindow.supported ? DragToMoveArea(child: child) : child;
}

/// Opens the settings (language lives there).
class _SettingsButton extends StatelessWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context) => _WindowButton(icon: Icons.settings_outlined, tooltip: tr('Settings', 'Настройки'), onTap: () => showSettings(context));
}

class _WindowButtons extends StatelessWidget {
  const _WindowButtons();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _WindowButton(icon: Icons.remove, tooltip: tr('Minimize', 'Свернуть'), onTap: DesktopWindow.instance.minimize),
      _WindowButton(icon: Icons.crop_square, tooltip: tr('Maximize', 'Развернуть'), onTap: DesktopWindow.instance.toggleMaximize),
      _WindowButton(icon: Icons.close, tooltip: tr('Close', 'Закрыть'), danger: true, onTap: DesktopWindow.instance.close),
    ],
  );
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({required this.icon, required this.tooltip, required this.onTap, this.danger = false});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool danger;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) {
    final base = widget.danger ? HmColors.error : HmColors.accent;
    final color = _hot ? base : HmColors.muted;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hot = true),
        onExit: (_) => setState(() => _hot = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 32,
            height: 28,
            margin: const EdgeInsets.only(left: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: HmColors.tint(base, _hot ? 0.10 : 0.0), borderRadius: BorderRadius.circular(6)),
            child: Icon(widget.icon, size: 16, color: color),
          ),
        ),
      ),
    );
  }
}

/// A header pictogram: the section's icon, its name in the tooltip.
class _NavLink extends StatefulWidget {
  const _NavLink({required this.icon, required this.label, required this.onTap, this.active = false, this.count = 0});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final int count; // a badge on the icon's corner

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) {
    const base = HmColors.accent;
    final lit = widget.active;
    final alpha = (lit ? 0.08 : 0.0) + (_hot ? 0.10 : 0.0);
    return Tooltip(
      message: widget.label,
      child: Semantics(
        button: true,
        selected: widget.active,
        label: widget.label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hot = true),
          onExit: (_) => setState(() => _hot = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 36,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: HmColors.tint(base, alpha),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: lit ? HmColors.tint(base, HmColors.ring) : Colors.transparent),
                  ),
                  child: Icon(widget.icon, size: 18, color: lit || _hot ? base : HmColors.muted),
                ),
                if (widget.count > 0) Positioned(right: -8, top: -8, child: IgnorePointer(child: _Count(widget.count))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The number of open sessions on the Terminal pictogram.
class _Count extends StatelessWidget {
  const _Count(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 18),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: HmColors.accent, borderRadius: BorderRadius.circular(9)),
    child: Text(count > 99 ? '99+' : '$count', style: HmText.nav.copyWith(color: HmColors.bg, fontSize: 10)),
  );
}

/// Phone header: logo and the live connection dot.
class _MobileHeader extends StatelessWidget {
  const _MobileHeader();

  // Const in the shell, so the parent's rebuild skips it: listens to [core] itself.
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: core, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) => _TitleBar(
    child: Container(
      height: 56,
      padding: const EdgeInsets.only(left: 16, right: 8),
      decoration: BoxDecoration(
        gradient: _headerGradient,
        border: const Border(bottom: BorderSide(color: HmColors.border)),
      ),
      child: Row(
        children: [
          // Takes the free space and gives way first in a narrow window.
          Expanded(
            child: Text('Postern', style: HmText.logo.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          HmDot(ok: core.conn == Conn.ready, label: core.conn == Conn.ready ? tr('Online', 'В сети') : tr('Offline', 'Не в сети')),
          const SizedBox(width: 8),
          const _SettingsButton(),
          if (DesktopWindow.supported) ...[const _HeaderSeparator(), const _WindowButtons()],
        ],
      ),
    ),
  );
}

/// Desktop status bar (24 px, like Cellar's): the core state on the left;
/// the device, Shard sync (opens the Shard section) and version on the right.
class _Footer extends StatelessWidget {
  const _Footer();

  // Const in the shell, so the parent's rebuild skips it: listens to [core] itself.
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: core, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final st = core.state;
    final sync = core.sync;
    final (text, color) = switch (core.conn) {
      Conn.connecting => (tr('Starting…', 'Запуск…'), HmColors.warning),
      Conn.failed => (core.error ?? tr('No connection to the core', 'Нет связи с ядром'), HmColors.error),
      Conn.ready => (tr('Core', 'Ядро'), HmColors.ok),
    };
    final (syncText, syncColor) = switch (sync.phase) {
      SyncState_Phase.SYNCED => (tr('Shard: synced', 'Shard: синхронизировано'), HmColors.ok),
      SyncState_Phase.PAIRING => (tr('Shard: confirm ${sync.pairingCode}', 'Shard: подтвердите ${sync.pairingCode}'), HmColors.warning),
      SyncState_Phase.OFFLINE => (tr('Shard: offline', 'Shard: нет хранилища'), HmColors.warning),
      SyncState_Phase.LOCKED => (tr('Shard: locked', 'Shard: заблокирован'), HmColors.warning),
      SyncState_Phase.NOT_RUNNING => (tr('Shard: not running', 'Shard: не запущен'), HmColors.muted),
      SyncState_Phase.NO_VAULT => (tr('Shard: not set up', 'Shard: не настроен'), HmColors.muted),
      SyncState_Phase.ERROR => (tr('Shard: error', 'Shard: ошибка'), HmColors.error),
      _ => (tr('Standalone', 'Автономно'), HmColors.muted),
    };
    final differs = st != null && core.conn == Conn.ready && (st.coreVersion != AppConfig.version || st.coreBuild != AppConfig.buildId)
        ? tr('Core ${st.coreVersion} ${st.coreBuild} differs from the app', 'Ядро ${st.coreVersion} ${st.coreBuild} не совпадает с приложением')
        : null;
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: HmColors.surface,
        border: Border(top: BorderSide(color: HmColors.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.circle, size: 8, color: color),
          const SizedBox(width: 6),
          // Not flex: a Flexible here would take half the free space from the
          // Expanded below and leave the right-hand texts mid-bar.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
            child: Text(text, style: HmText.footer, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (core.conn == Conn.failed) ...[
            const SizedBox(width: 8),
            HmButton(tr('Retry', 'Повторить'), small: true, variant: HmVariant.neutral, onPressed: core.connect),
          ],
          // The only flex child: fills the bar, right-aligned.
          Expanded(
            child: Text(sync.deviceName, style: HmText.footer, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right),
          ),
          const SizedBox(width: 16),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => AppShell.go(context, Section.sync),
              child: Row(
                children: [
                  Icon(Icons.cloud_outlined, size: 12, color: syncColor),
                  const SizedBox(width: 6),
                  Text(syncText, style: HmText.footer.copyWith(color: syncColor)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          if (differs == null)
            Text('Postern ${AppConfig.version}', style: HmText.footer)
          else
            Tooltip(
              message: differs,
              child: Text('Postern ${AppConfig.version}${tr(' · core differs', ' · ядро другое')}', style: HmText.footer.copyWith(color: HmColors.warning)),
            ),
        ],
      ),
    );
  }
}
