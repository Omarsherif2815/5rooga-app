import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/widgets/pick_time.dart';

void main() {
  testWidgets('shows AM / PM even when the phone uses 24-hour time', (
    tester,
  ) async {
    TimeOfDay? picked;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await pickTime(
                context,
                const TimeOfDay(hour: 20, minute: 0),
              );
            },
            child: const Text('Pick'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    expect(find.text('AM'), findsOneWidget);
    expect(find.text('PM'), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(picked, const TimeOfDay(hour: 20, minute: 0));
  });
}
