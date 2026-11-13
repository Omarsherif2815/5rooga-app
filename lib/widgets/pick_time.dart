import 'package:flutter/material.dart';

/// The time picker, always in 12-hour format with AM / PM (even when the
/// phone is set to 24-hour time). Null when the user cancels.
Future<TimeOfDay?> pickTime(BuildContext context, TimeOfDay initialTime) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
      child: child!,
    ),
  );
}
