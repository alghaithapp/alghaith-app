import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../utils/merchant_profile_fields.dart';

/// اختيار أوقات العمل بطريقة واضحة: ملخص + اختصارات + رقائق ساعات.
class MerchantWorkingHoursPicker extends StatelessWidget {
  const MerchantWorkingHoursPicker({
    super.key,
    required this.openTime,
    required this.closeTime,
    required this.onOpenTimeChanged,
    required this.onCloseTimeChanged,
  });

  final String openTime;
  final String closeTime;
  final ValueChanged<String> onOpenTimeChanged;
  final ValueChanged<String> onCloseTimeChanged;

  static const _brand = Color(0xFFF01008);

  /// ساعات كاملة من 6 صباحاً حتى منتصف الليل (للرقائق).
  static const List<String> _hourChips = [
    '06:00',
    '07:00',
    '08:00',
    '09:00',
    '10:00',
    '11:00',
    '12:00',
    '13:00',
    '14:00',
    '15:00',
    '16:00',
    '17:00',
    '18:00',
    '19:00',
    '20:00',
    '21:00',
    '22:00',
    '23:00',
    '00:00',
  ];

  static const List<({String label, String open, String close})> _presets = [
    (label: '8 ص – 2 م', open: '08:00', close: '14:00'),
    (label: '9 ص – 5 م', open: '09:00', close: '17:00'),
    (label: '10 ص – 10 م', open: '10:00', close: '22:00'),
    (label: '8 ص – 11 م', open: '08:00', close: '23:00'),
  ];

  /// يُستخدم من منتقي ورديات الطبيب — نُبقي الورقة السفلية متاحة هناك.
  static Future<TimeOfDay?> showArabicTimePickerSheet(
    BuildContext context, {
    required TimeOfDay initial,
    required String title,
    required String periodHint,
  }) {
    return _showArabicTimePickerSheet(
      context,
      initial: initial,
      title: title,
      periodHint: periodHint,
    );
  }

  static Future<TimeOfDay?> _showArabicTimePickerSheet(
    BuildContext context, {
    required TimeOfDay initial,
    required String title,
    required String periodHint,
  }) {
    return showModalBottomSheet<TimeOfDay>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final bottomInset = MediaQuery.viewPaddingOf(sheetContext).bottom;
        final pickerHeight = (MediaQuery.sizeOf(sheetContext).height * 0.28)
            .clamp(200.0, 280.0);
        var selected = initial;
        final initialDateTime = DateTime(
          2020,
          1,
          1,
          initial.hour,
          initial.minute,
        );

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + bottomInset),
            child: Material(
              color: Colors.white,
              elevation: 12,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: StatefulBuilder(
                builder: (context, setSheetState) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                        child: Row(
                          children: [
                            TextButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              child: const Text(
                                'إلغاء',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    title,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w900,
                                      fontSize: 17,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    periodHint,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 13,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  Navigator.pop(sheetContext, selected),
                              style: AppButtonStyles.accentFilled(
                                borderRadius: BorderRadius.circular(12),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 10,
                                ),
                              ),
                              child: const Text(
                                'تأكيد',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      SizedBox(
                        height: pickerHeight,
                        width: double.infinity,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: CupertinoTheme(
                            data: const CupertinoThemeData(
                              brightness: Brightness.light,
                              scaffoldBackgroundColor: Colors.white,
                              primaryColor: _brand,
                              textTheme: CupertinoTextThemeData(
                                dateTimePickerTextStyle: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1A1A1A),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            child: CupertinoDatePicker(
                              mode: CupertinoDatePickerMode.time,
                              use24hFormat: true,
                              initialDateTime: initialDateTime,
                              backgroundColor: Colors.white,
                              onDateTimeChanged: (dateTime) {
                                setSheetState(() {
                                  selected = TimeOfDay(
                                    hour: dateTime.hour,
                                    minute: dateTime.minute,
                                  );
                                });
                              },
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                        child: Text(
                          MerchantProfileFields.formatArabicWorkingPeriod(
                            MerchantProfileFields.storageFromTimeOfDay(
                              selected,
                            ),
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 22,
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  String get _summary {
    final open = MerchantProfileFields.formatArabicWorkingPeriod(openTime);
    final close = MerchantProfileFields.formatArabicWorkingPeriod(closeTime);
    if (open.isEmpty && close.isEmpty) {
      return 'لم تُحدَّد ساعات العمل بعد';
    }
    if (open.isEmpty) return 'يغلق في $close';
    if (close.isEmpty) return 'يفتح من $open';
    return 'مفتوح من $open إلى $close';
  }

  String _chipLabel(String stored) {
    final label = MerchantProfileFields.formatArabicWorkingPeriod(stored);
    if (label.isEmpty) return stored;
    // أقصر للرقائق: «9:00 ص» بدل «9:00 صباحاً»
    return label
        .replaceAll('صباحاً', 'ص')
        .replaceAll('مساءً', 'م');
  }

  bool _matchesPreset(String open, String close) {
    return openTime.trim().startsWith(open.substring(0, 5)) &&
        closeTime.trim().startsWith(close.substring(0, 5));
  }

  bool _isSelectedHour(String value, String chip) {
    final tod = MerchantProfileFields.toTimeOfDay(value);
    if (tod == null) return false;
    final chipTod = MerchantProfileFields.toTimeOfDay(chip);
    if (chipTod == null) return false;
    return tod.hour == chipTod.hour && tod.minute == chipTod.minute;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'أوقات العمل',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w900,
            fontSize: 15,
            color: Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8EE),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _brand.withValues(alpha: 0.28),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.schedule_rounded, color: _brand, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _summary,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    height: 1.4,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'اختصار سريع',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: Colors.grey.shade700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _presets.map((preset) {
            final selected = _matchesPreset(preset.open, preset.close);
            return ChoiceChip(
              label: Text(
                preset.label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: selected
                      ? Colors.white
                      : Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : const Color(0xFF1A1A1A),
                ),
              ),
              selected: selected,
              selectedColor: _brand,
              backgroundColor:
                  Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF2A2A2E)
                      : Colors.white,
              side: BorderSide(
                color: selected
                    ? _brand
                    : Colors.grey.shade300,
              ),
              onSelected: (_) {
                onOpenTimeChanged(preset.open);
                onCloseTimeChanged(preset.close);
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        _HourChipRow(
          title: 'يفتح من',
          icon: Icons.wb_sunny_rounded,
          iconColor: const Color(0xFFF57C00),
          selectedValue: openTime,
          chips: _hourChips,
          chipLabelBuilder: _chipLabel,
          isSelected: (chip) => _isSelectedHour(openTime, chip),
          onSelected: onOpenTimeChanged,
        ),
        const SizedBox(height: 14),
        _HourChipRow(
          title: 'يغلق في',
          icon: Icons.nights_stay_rounded,
          iconColor: const Color(0xFF5C6BC0),
          selectedValue: closeTime,
          chips: _hourChips,
          chipLabelBuilder: _chipLabel,
          isSelected: (chip) => _isSelectedHour(closeTime, chip),
          onSelected: onCloseTimeChanged,
        ),
      ],
    );
  }
}

class _HourChipRow extends StatelessWidget {
  const _HourChipRow({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.selectedValue,
    required this.chips,
    required this.chipLabelBuilder,
    required this.isSelected,
    required this.onSelected,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final String selectedValue;
  final List<String> chips;
  final String Function(String) chipLabelBuilder;
  final bool Function(String) isSelected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: iconColor),
            const SizedBox(width: 6),
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            if (MerchantProfileFields.formatArabicWorkingPeriod(selectedValue)
                .isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                MerchantProfileFields.formatArabicWorkingPeriod(selectedValue),
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: chips.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final chip = chips[index];
              final selected = isSelected(chip);
              return ChoiceChip(
                label: Text(
                  chipLabelBuilder(chip),
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: selected ? Colors.white : const Color(0xFF1A1A1A),
                  ),
                ),
                selected: selected,
                selectedColor: MerchantWorkingHoursPicker._brand,
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: selected
                      ? MerchantWorkingHoursPicker._brand
                      : Colors.grey.shade300,
                ),
                onSelected: (_) => onSelected(chip),
              );
            },
          ),
        ),
      ],
    );
  }
}
