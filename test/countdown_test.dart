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

    // The time of day on the saved date is ignored.
    await show(DateTime(2027, 1, 2, 15, 30));
    expect(find.text('2'), findsOneWidget);
    expect(find.text('00'), findsNWidgets(2));
    expect(find.text('03'), findsOneWidget);
    await tick();
    expect(find.text('02'), findsOneWidget);

    await show(DateTime(2026, 12, 31));
    await tick();
    expect(find.text('01'), findsOneWidget);
    await tick();
    expect(find.text('Today is the day!'), findsOneWidget);

    await show(DateTime(2026, 12, 30));
    expect(find.text('Married'), findsOneWidget);
  });
}
