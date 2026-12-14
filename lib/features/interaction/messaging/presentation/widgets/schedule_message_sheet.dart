import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Quick-preset and custom date/time picker sheet for scheduling a message.
class ScheduleMessageSheet extends StatelessWidget {
  const ScheduleMessageSheet({super.key});

  static Future<DateTime?> show(BuildContext context) {
    HapticFeedback.mediumImpact();
    return showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const ScheduleMessageSheet(),
    );
  }

  Future<void> _pickCustomDateTime(BuildContext context) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 15))),
    );
    if (time == null || !context.mounted) return;

    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (selected.isAfter(DateTime.now())) {
      Navigator.of(context).pop(selected);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose a future time.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final now = DateTime.now();
    final inOneHour = now.add(const Duration(hours: 1));
    final tonight8 = DateTime(now.year, now.month, now.day, 20, 0);
    final tomorrow9 = DateTime(now.year, now.month, now.day + 1, 9, 0);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.textMuted.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Schedule Message',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(LucideIcons.clock, color: colors.questBlue),
              title: Text('In 1 hour', style: TextStyle(color: colors.textPrimary)),
              onTap: () => Navigator.of(context).pop(inOneHour),
            ),
            if (tonight8.isAfter(now))
              ListTile(
                leading: Icon(LucideIcons.moon, color: colors.questBlue),
                title: Text(
                  'Tonight at 8:00 PM',
                  style: TextStyle(color: colors.textPrimary),
                ),
                onTap: () => Navigator.of(context).pop(tonight8),
              ),
            ListTile(
              leading: Icon(LucideIcons.sunrise, color: colors.questBlue),
              title: Text(
                'Tomorrow at 9:00 AM',
                style: TextStyle(color: colors.textPrimary),
              ),
              onTap: () => Navigator.of(context).pop(tomorrow9),
            ),
            ListTile(
              leading: Icon(LucideIcons.calendarClock, color: colors.questBlue),
              title: Text(
                'Pick Date & Time...',
                style: TextStyle(color: colors.textPrimary),
              ),
              onTap: () => _pickCustomDateTime(context),
            ),
          ],
        ),
      ),
    );
  }
}
