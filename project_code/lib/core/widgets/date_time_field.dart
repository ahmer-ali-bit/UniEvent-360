import 'package:material_ui/material_ui.dart';

import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/date_utils.dart';
import '../utils/extensions.dart';
import '../utils/formatters.dart';

enum DateTimeFieldMode { date, time, dateTime }

/// Tap-to-pick date/time field (values are real instants; shown in PKT).
class DateTimeField extends FormField<DateTime> {
  DateTimeField({
    super.key,
    String? label,
    String hint = 'Select',
    DateTime? value,
    required ValueChanged<DateTime> onChanged,
    DateTimeFieldMode mode = DateTimeFieldMode.dateTime,
    DateTime? firstDate,
    DateTime? lastDate,
    super.validator,
    IconData? icon,
    super.enabled,
  }) : super(
         initialValue: value,
         autovalidateMode: AutovalidateMode.onUserInteraction,
         builder: (state) {
           final context = state.context;
           final p = context.palette;
           final v = state.value;
           final text = v == null
               ? null
               : switch (mode) {
                   DateTimeFieldMode.date => Formatters.dateWithDay(v),
                   DateTimeFieldMode.time => Formatters.time(v),
                   DateTimeFieldMode.dateTime => Formatters.dateTime(v),
                 };

           Future<void> pick() async {
             final now = DateTime.now();
             final initialPkt = DateUtilsX.toPkt(v ?? now);
             DateTime? pickedDate;
             TimeOfDay? pickedTime;
             if (mode != DateTimeFieldMode.time) {
               final first = DateUtilsX.toPkt(
                 firstDate ?? now.subtract(const Duration(days: 365)),
               );
               final last = DateUtilsX.toPkt(
                 lastDate ?? now.add(const Duration(days: 730)),
               );
               final init = DateTime(
                 initialPkt.year,
                 initialPkt.month,
                 initialPkt.day,
               );
               final f = DateTime(first.year, first.month, first.day);
               final l = DateTime(last.year, last.month, last.day);
               pickedDate = await showDatePicker(
                 context: context,
                 initialDate: init.isBefore(f)
                     ? f
                     : (init.isAfter(l) ? l : init),
                 firstDate: f,
                 lastDate: l,
               );
               if (pickedDate == null || !context.mounted) return;
             }
             if (mode != DateTimeFieldMode.date) {
               pickedTime = await showTimePicker(
                 context: context,
                 initialTime: TimeOfDay(
                   hour: initialPkt.hour,
                   minute: initialPkt.minute,
                 ),
               );
               if (pickedTime == null) return;
             }
             final d =
                 pickedDate ??
                 DateTime(initialPkt.year, initialPkt.month, initialPkt.day);
             final t =
                 pickedTime ??
                 (mode == DateTimeFieldMode.date
                     ? const TimeOfDay(hour: 0, minute: 0)
                     : TimeOfDay(
                         hour: initialPkt.hour,
                         minute: initialPkt.minute,
                       ));
             final result = DateUtilsX.fromPkt(
               d.year,
               d.month,
               d.day,
               t.hour,
               t.minute,
             );
             state.didChange(result);
             onChanged(result);
           }

           return Column(
             crossAxisAlignment: CrossAxisAlignment.start,
             mainAxisSize: MainAxisSize.min,
             children: [
               if (label != null) ...[
                 Text(
                   label,
                   style: AppTextStyles.bodyMedium.copyWith(
                     color: p.textPrimary,
                   ),
                 ),
                 AppSpacing.v8,
               ],
               InkWell(
                 onTap: state.widget.enabled ? pick : null,
                 borderRadius: AppRadius.brMd,
                 child: InputDecorator(
                   isEmpty: v == null,
                   decoration: InputDecoration(
                     hintText: hint,
                     errorText: state.errorText,
                     fillColor: state.widget.enabled
                         ? p.surfaceVariant
                         : p.fieldLocked,
                     prefixIcon: Icon(
                       icon ??
                           (mode == DateTimeFieldMode.time
                               ? Icons.access_time_rounded
                               : Icons.calendar_today_outlined),
                       size: 20,
                     ),
                     suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded),
                   ),
                   child: text == null
                       ? null
                       : Text(
                           text,
                           style: AppTextStyles.body.copyWith(
                             color: p.textPrimary,
                           ),
                           maxLines: 1,
                           overflow: TextOverflow.ellipsis,
                         ),
                 ),
               ),
             ],
           );
         },
       );
}
