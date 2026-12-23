import 'package:flutter_test/flutter_test.dart';
import 'package:vayu_flutter/services/productivity_service.dart';
import 'package:vayu_flutter/services/reminder_automation_service.dart';

void main() {
  test('Reports only actual reminder delivery capabilities', () {
    expect(const ReminderScheduleResult().summary, contains('Saved only'));
    expect(
      const ReminderScheduleResult(cloudScheduled: true).summary,
      contains('phone notification unavailable'),
    );
    expect(
      const ReminderScheduleResult(deviceScheduled: true).summary,
      contains('cloud automation unavailable'),
    );
    expect(
      const ReminderScheduleResult(
        cloudScheduled: true,
        deviceScheduled: true,
      ).summary,
      contains('notification scheduled'),
    );
  });

  test(
    'Reminder note round-trips scheduled time and keeps existing JSON format',
    () {
      final due = DateTime.utc(2027, 1, 10, 2, 30);
      final note = NoteItem(
        id: 'reminder-test',
        title: 'Study',
        remindAt: due,
        createdAt: DateTime.utc(2027, 1, 9),
      );
      final restored = NoteItem.fromJson(note.toJson());
      expect(restored.remindAt, due);
      expect(restored.copyWith(isCompleted: true).isCompleted, true);
      expect(restored.copyWith(isCompleted: true).remindAt, due);
      expect(restored.scheduleResult.cloudScheduled, false);
    },
  );
}
