import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/material.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../theme/tokens.dart';
import '../../core/dates.dart';

/// What the date picker answers: a day, or "no date" (only offered for the end date).
class DatePicked {
  const DatePicked(this.date);
  final DateTime? date;
}

/// A day picker in a sheet; null when cancelled. [allowClear] adds "No end date".
Future<DatePicked?> pickRecurringDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime min,
  bool allowClear = false,
  String title = 'Date',
}) async {
  var picked = initial.isBefore(min) ? min : initial;
  return showAppSheet<DatePicked>(
    context,
    detents: false,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: title,
          leading: SheetAction(
            'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          trailing: SheetAction(
            'Done',
            strong: true,
            onPressed: () => Navigator.of(ctx).pop(DatePicked(picked)),
          ),
        ),
        SizedBox(
          height: 216,
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            initialDateTime: initial.isBefore(min) ? min : initial,
            minimumDate: min,
            maximumDate: DateTime(zonedNowOf(context).year + 30),
            onDateTimeChanged: (d) {
              Haptics.select();
              picked = d;
            },
          ),
        ),
        if (allowClear)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.m),
            child: TextButton(
              onPressed: () => Navigator.of(ctx).pop(const DatePicked(null)),
              child: const Text('No end date'),
            ),
          )
        else
          const SizedBox(height: AppSpace.m),
      ],
    ),
  );
}
