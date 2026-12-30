import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knots/features/dashboard.dart';

void main() {
  testWidgets('countdown ticks every second until the wedding day', (t) async {
    var now = DateTime(2026, 12, 30, 23, 59, 57);
    Future<void> show(DateTime date) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Countdown(date, now: () => now)),
      ),
    );
    Future<void> tick() {
      now = now.add(const Duration(seconds: 1));
      return t.pump(const Duration(milliseconds: 1005));
    }

    // All digits on screen, left to right: days, hours, minutes, seconds.
    String digits() => t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data!)
        .where((s) => RegExp(r'^\d$').hasMatch(s))
        .join();

    // The time of day on the saved date is ignored.
    await show(DateTime(2027, 1, 2, 15, 30));
    expect(digits(), '2000003');
    await tick();

    // Mid-slide the new digit comes from above and the old one leaves below.
    await t.pump(const Duration(milliseconds: 100));
    final old = find.byKey(const ValueKey('3'));
    expect(old, findsOneWidget);
    final oldTop = t.getTopLeft(old).dy;
    final newTop = t.getTopLeft(find.byKey(const ValueKey('2')).last).dy;
    expect(newTop, lessThan(oldTop));
    await t.pump(const Duration(milliseconds: 500));
    expect(digits(), '2000002');

    await show(DateTime(2026, 12, 31));
    await tick();
    await t.pump(const Duration(milliseconds: 500));
    expect(digits(), '0000001');
    await tick();
    expect(find.text('Today is the day!'), findsOneWidget);

    await show(DateTime(2026, 12, 30));
    expect(find.text('Married'), findsOneWidget);
  });
}
