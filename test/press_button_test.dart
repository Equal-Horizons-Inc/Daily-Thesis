import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:daily_thesis/widgets/press_button.dart';

void main() {
  final hapticCalls = <MethodCall>[];

  setUp(() {
    hapticCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          hapticCalls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('enabled button gives one haptic when tapped', (tester) async {
    var pressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PressButton(
            onPressed: () => pressed++,
            child: const Text('Continue'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(pressed, 1);
    final feedbackCalls = hapticCalls
        .where((call) => call.method == 'HapticFeedback.vibrate')
        .toList();
    expect(feedbackCalls, hasLength(1));
    expect(feedbackCalls.single.arguments, 'HapticFeedbackType.lightImpact');
  });

  testWidgets('disabled button is not actionable and gives no haptic', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PressButton(onPressed: null, child: Text('Get Started')),
        ),
      ),
    );

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(
      hapticCalls.where((call) => call.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );
    expect(
      tester.getSemantics(find.byType(PressButton)),
      matchesSemantics(
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        hasTapAction: false,
      ),
    );
  });

  testWidgets('cancelled tap gives no haptic', (tester) async {
    var pressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PressButton(
            onPressed: () => pressed++,
            child: const Text('Continue'),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Continue')),
    );
    await gesture.moveBy(const Offset(100, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(pressed, 0);
    expect(
      hapticCalls.where((call) => call.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );
  });
}
