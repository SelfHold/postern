import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postern/core/desktop/primary_selection.dart';
import 'package:postern/presentation/terminal/terminal_pane.dart';
import 'package:xterm/xterm.dart';

void main() {
  late Terminal terminal;
  late List<String> output;
  String? clipboard, primary;

  Future<void> pump(WidgetTester tester, {bool readOnly = false}) async {
    output = [];
    clipboard = 'from-clipboard';
    primary = 'from-primary';
    terminal = Terminal()..onOutput = output.add;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') clipboard = (c.arguments as Map)['text'] as String;
      return c.method == 'Clipboard.getData' ? {'text': clipboard} : null;
    });
    messenger.setMockMethodCallHandler(PrimarySelection.channel, (c) async {
      if (c.method == 'set') primary = c.arguments as String;
      return c.method == 'get' ? primary : null;
    });
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TerminalPane(terminal, focusNode: focus, theme: TerminalThemes.defaultTheme, textStyle: const TerminalStyle(), readOnly: readOnly),
        ),
      ),
    );
    await tester.pumpAndSettle();
    terminal.write('hello world');
    await tester.pump();
  }

  Future<void> click(WidgetTester tester, int button) async {
    await tester.tapAt(tester.getCenter(find.byType(TerminalPane)), buttons: button, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
  }

  Future<void> drag(WidgetTester tester) async {
    final origin = tester.getTopLeft(find.byType(TerminalPane));
    final g = await tester.startGesture(origin + const Offset(9, 14), kind: PointerDeviceKind.mouse);
    await g.moveTo(origin + const Offset(200, 14));
    await g.moveTo(origin + const Offset(400, 14));
    await g.up();
    await tester.pumpAndSettle();
  }

  Future<void> chord(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
    for (final k in keys) {
      await tester.sendKeyDownEvent(k);
    }
    for (final k in keys.reversed) {
      await tester.sendKeyUpEvent(k);
    }
    await tester.pumpAndSettle();
  }

  const ctrl = LogicalKeyboardKey.controlLeft, shift = LogicalKeyboardKey.shiftLeft;

  testWidgets('the right button opens a menu and pastes nothing by itself', (tester) async {
    await pump(tester);
    await click(tester, kSecondaryButton);
    expect(find.text('Copy'), findsOneWidget);
    expect(output, isEmpty);
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(output.join(), 'from-clipboard');
  });

  testWidgets('selecting fills PRIMARY only; the menu copies to the clipboard', (tester) async {
    await pump(tester);
    await drag(tester);
    expect(primary, contains('world'));
    expect(clipboard, 'from-clipboard');
    await click(tester, kSecondaryButton);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(clipboard, contains('world'));
  });

  testWidgets('Shift+click extends the selection', (tester) async {
    await pump(tester);
    terminal.write('\r\nsecond line\r\nthird line');
    await tester.pump();
    await drag(tester);
    expect(primary, isNot(contains('third')));
    final origin = tester.getTopLeft(find.byType(TerminalPane));
    final line = (tester.getSize(find.byType(TerminalPane)).height - 16) / terminal.viewHeight;
    await tester.sendKeyDownEvent(shift);
    await tester.tapAt(origin + Offset(60, 8 + line * 2.5), kind: PointerDeviceKind.mouse);
    await tester.sendKeyUpEvent(shift);
    await tester.pumpAndSettle();
    expect(primary, startsWith('hello world\nsecond line\nthi'));
    expect(primary, isNot(contains('third line')));
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('dragging past the top edge scrolls back', (tester) async {
    await pump(tester);
    terminal.write(List.generate(300, (i) => '\r\nrow $i').join());
    await tester.pumpAndSettle();
    final origin = tester.getTopLeft(find.byType(TerminalPane));
    final g = await tester.startGesture(origin + const Offset(20, 40), kind: PointerDeviceKind.mouse);
    await g.moveTo(origin + const Offset(20, 30));
    await g.moveTo(origin + const Offset(20, -200));
    await tester.pump(const Duration(seconds: 2));
    await g.up();
    await tester.pumpAndSettle();
    expect('\n'.allMatches(primary!).length, greaterThan(terminal.viewHeight * 2));
  });

  testWidgets('the middle button and Shift+Insert paste PRIMARY', (tester) async {
    await pump(tester);
    await click(tester, kMiddleMouseButton);
    expect(output.join(), 'from-primary');
    expect(find.text('Copy'), findsNothing);
    output.clear();
    await chord(tester, [shift, LogicalKeyboardKey.insert]);
    expect(output.join(), 'from-primary');
  });

  testWidgets('Ctrl+Shift+A/C/V work; Ctrl+V and Ctrl+A go to the shell', (tester) async {
    await pump(tester);
    await chord(tester, [ctrl, shift, LogicalKeyboardKey.keyA]);
    await chord(tester, [ctrl, shift, LogicalKeyboardKey.keyC]);
    expect(clipboard!.trim(), 'hello world');
    await chord(tester, [ctrl, shift, LogicalKeyboardKey.keyV]);
    expect(output.join().trim(), 'hello world');
    output.clear();
    await chord(tester, [ctrl, LogicalKeyboardKey.keyV]);
    await chord(tester, [ctrl, LogicalKeyboardKey.keyA]);
    expect(output.join(), '\x16\x01');
  });

  testWidgets('a program with mouse reporting gets the click, Shift opens the menu', (tester) async {
    await pump(tester);
    terminal.write('\x1b[?1000h\x1b[?1006h');
    await click(tester, kSecondaryButton);
    expect(find.text('Copy'), findsNothing);
    expect(output, isNotEmpty);
    output.clear();
    await tester.sendKeyDownEvent(shift);
    await click(tester, kSecondaryButton);
    await tester.sendKeyUpEvent(shift);
    expect(find.text('Copy'), findsOneWidget);
    expect(output, isEmpty);
  });

  testWidgets('a closed session accepts no paste', (tester) async {
    await pump(tester, readOnly: true);
    await click(tester, kMiddleMouseButton);
    await click(tester, kSecondaryButton);
    await tester.tap(find.text('Paste'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(output, isEmpty);
  });
}
