import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postern/data/sessions.dart';
import 'package:postern/presentation/terminal/fullscreen.dart';

void main() {
  late TestGesture mouse;

  Future<void> pump(WidgetTester tester) async {
    final s = DesktopSession('h', 'Remote')
      ..started = true
      ..status = SessionStatus.open
      ..width = 800
      ..height = 600;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FullscreenDesktop(session: s)),
      ),
    );
    mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(400, 300));
    await tester.pump();
  }

  final bar = find.text('Exit full screen');

  testWidgets('the bar shows near the top edge, not only at 0', (tester) async {
    await pump(tester);
    expect(bar, findsNothing);
    await mouse.moveTo(const Offset(400, 6));
    await tester.pump();
    expect(bar, findsOneWidget);
    await mouse.moveTo(const Offset(400, 200));
    await tester.pump();
    expect(bar, findsNothing);
    await mouse.removePointer();
  });

  testWidgets('the bar shows when the pointer leaves through the top', (tester) async {
    await pump(tester);
    await mouse.moveTo(const Offset(400, 20));
    await tester.pump();
    expect(bar, findsNothing);
    await mouse.removePointer(location: const Offset(400, 5));
    await tester.pump();
    expect(bar, findsOneWidget);
  });

  testWidgets('leaving elsewhere does not show it', (tester) async {
    await pump(tester);
    await mouse.removePointer(location: const Offset(0, 300));
    await tester.pump();
    expect(bar, findsNothing);
  });
}
