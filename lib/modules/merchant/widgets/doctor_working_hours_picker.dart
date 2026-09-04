import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../utils/merchant_profile_fields.dart';
import 'merchant_working_hours_picker.dart';

class DoctorShiftHours {
  const DoctorShiftHours({
    required this.morningEnabled,
    required this.morningOpenTime,
    required this.morningCloseTime,
    required this.eveningEnabled,
    required this.eveningOpenTime,
    required this.eveningCloseTime,
  });

  final bool morningEnabled;
  final String morningOpenTime;
  final String morningCloseTime;
  final bool eveningEnabled;
  final String eveningOpenTime;
  final String eveningCloseTime;

  static const defaults = DoctorShiftHours(
    morningEnabled: true,
    morningOpenTime: '09:00',
    morningCloseTime: '13:00',
    eveningEnabled: true,
    eveningOpenTime: '16:00',
    eveningCloseTime: '21:00',
  );

  factory DoctorShiftHours.fromMap(Map<String, dynamic>? map) {
    final sources = <Map<String, dynamic>?>[
      map,
      if (map != null && map['beauty_meta'] is Map)
        Map<String, dynamic>.from(map['beauty_meta'] as Map),
      if (map != null && map['beautyMeta'] is Map)
        Map<String, dynamic>.from(map['beautyMeta'] as Map),
      if (map != null && map['professional_info'] is Map)
        Map<String, dynamic>.from(map['professional_info'] as Map),
      if (map != null && map['professionalInfo'] is Map)
        Map<String, dynamic>.from(map['professionalInfo'] as Map),
    ];
    String read(List<String> keys) {
      for (final source in sources) {
        if (source == null) continue;
        for (final key in keys) {
          final formatted = MerchantProfileFields.formatTimeDisplay(source[key]);
          if (formatted.isNotEmpty) return formatted;
        }
      }
      return '';
    }

    final morningOpen = read(['morningOpenTime', 'morning_open_time']);
    final morningClose = read(['morningCloseTime', 'morning_close_time']);
    final eveningOpen = read(['eveningOpenTime', 'evening_open_time']);
    final eveningClose = read(['eveningCloseTime', 'evening_close_time']);
    final hasMorning = morningOpen.isNotEmpty && morningClose.isNotEmpty;
    final hasEvening = eveningOpen.isNotEmpty && eveningClose.isNotEmpty;
    if (!hasMorning && !hasEvening) {
      return defaults;
    }
    return DoctorShiftHours(
      morningEnabled: hasMorning,
      morningOpenTime:
          morningOpen.isNotEmpty ? morningOpen : defaults.morningOpenTime,
      morningCloseTime:
          morningClose.isNotEmpty ? morningClose : defaults.morningCloseTime,
      eveningEnabled: hasEvening,
      eveningOpenTime:
          eveningOpen.isNotEmpty ? eveningOpen : defaults.eveningOpenTime,
      eveningCloseTime:
          eveningClose.isNotEmpty ? eveningClose : defaults.eveningCloseTime,
    );
  }

  DoctorShiftHours copyWith({
    bool? morningEnabled,
    String? morningOpenTime,
    String? morningCloseTime,
    bool? eveningEnabled,
    String? eveningOpenTime,
    String? eveningCloseTime,
  }) {
    return DoctorShiftHours(
      morningEnabled: morningEnabled ?? this.morningEnabled,
      morningOpenTime: morningOpenTime ?? this.morningOpenTime,
      morningCloseTime: morningCloseTime ?? this.morningCloseTime,
      eveningEnabled: eveningEnabled ?? this.eveningEnabled,
      eveningOpenTime: eveningOpenTime ?? this.eveningOpenTime,
      eveningCloseTime: eveningCloseTime ?? this.eveningCloseTime,
    );
  }

  String get openTime {
    if (morningEnabled && morningOpenTime.isNotEmpty) return morningOpenTime;
    if (eveningEnabled && eveningOpenTime.isNotEmpty) return eveningOpenTime;
    return '';
  }

  String get closeTime {
    if (eveningEnabled && eveningCloseTime.isNotEmpty) return eveningCloseTime;
    if (morningEnabled && morningCloseTime.isNotEmpty) return morningCloseTime;
    return '';
  }

  Map<String, dynamic> toPayload() {
    return {
      'openTime': openTime,
      'closeTime': closeTime,
      'morningOpenTime': morningEnabled ? morningOpenTime : '',
      'morning_open_time': morningEnabled ? morningOpenTime : '',
      'morningCloseTime': morningEnabled ? morningCloseTime : '',
      'morning_close_time': morningEnabled ? morningCloseTime : '',
      'eveningOpenTime': eveningEnabled ? eveningOpenTime : '',
      'evening_open_time': eveningEnabled ? eveningOpenTime : '',
      'eveningCloseTime': eveningEnabled ? eveningCloseTime : '',
      'evening_close_time': eveningEnabled ? eveningCloseTime : '',
    };
  }
}

class DoctorWorkingHoursPicker extends StatelessWidget {
  const DoctorWorkingHoursPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.showTitle = true,
  });

  final DoctorShiftHours value;
  final ValueChanged<DoctorShiftHours> onChanged;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final preset = !value.morningEnabled && value.eveningEnabled
        ? 'evening'
        : value.morningEnabled && !value.eveningEnabled
            ? 'morning'
            : value.morningEnabled && value.eveningEnabled
                ? 'both'
                : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTitle) ...[
          const Text(
            'أوقات الدوام',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: _PresetChip(
                label: 'صباحاً فقط',
                selected: preset == 'morning',
                onTap: () => onChanged(
                  value.copyWith(
                    morningEnabled: true,
                    eveningEnabled: false,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PresetChip(
                label: 'مساءً فقط',
                selected: preset == 'evening',
                onTap: () => onChanged(
                  value.copyWith(
                    morningEnabled: false,
                    eveningEnabled: true,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PresetChip(
                label: 'الفترتان',
                selected: preset == 'both',
                onTap: () => onChanged(
                  value.copyWith(
                    morningEnabled: true,
                    eveningEnabled: true,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _ShiftCard(
          title: 'الفترة الصباحية',
          enabled: value.morningEnabled,
          openTime: value.morningOpenTime,
          closeTime: value.morningCloseTime,
          onToggle: () => onChanged(
            value.copyWith(morningEnabled: !value.morningEnabled),
          ),
          onOpenChanged: (time) =>
              onChanged(value.copyWith(morningOpenTime: time)),
          onCloseChanged: (time) =>
              onChanged(value.copyWith(morningCloseTime: time)),
        ),
        const SizedBox(height: 10),
        _ShiftCard(
          title: 'الفترة المسائية',
          enabled: value.eveningEnabled,
          openTime: value.eveningOpenTime,
          closeTime: value.eveningCloseTime,
          onToggle: () => onChanged(
            value.copyWith(eveningEnabled: !value.eveningEnabled),
          ),
          onOpenChanged: (time) =>
              onChanged(value.copyWith(eveningOpenTime: time)),
          onCloseChanged: (time) =>
              onChanged(value.copyWith(eveningCloseTime: time)),
        ),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF007A7A) : const Color(0xFFF2F4F7),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 12,
              color: selected ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({
    required this.title,
    required this.enabled,
    required this.openTime,
    required this.closeTime,
    required this.onToggle,
    required this.onOpenChanged,
    required this.onCloseChanged,
  });

  final String title;
  final bool enabled;
  final String openTime;
  final String closeTime;
  final VoidCallback onToggle;
  final ValueChanged<String> onOpenChanged;
  final ValueChanged<String> onCloseChanged;

  Future<void> _pick(
    BuildContext context, {
    required bool isOpening,
  }) async {
    if (!enabled) return;
    final current = MerchantProfileFields.toTimeOfDay(
          isOpening ? openTime : closeTime,
        ) ??
        TimeOfDay(hour: isOpening ? 9 : 13, minute: 0);
    final picked = await MerchantWorkingHoursPicker.showArabicTimePickerSheet(
      context,
      initial: current,
      title: isOpening ? 'وقت الفتح' : 'وقت الإغلاق',
      periodHint: title,
    );
    if (picked == null) return;
    final stored = MerchantProfileFields.storageFromTimeOfDay(picked);
    if (isOpening) {
      onOpenChanged(stored);
    } else {
      onCloseChanged(stored);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.55,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: enabled ? const Color(0xFF007A7A) : const Color(0xFFE4E7EC),
            width: enabled ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: [
            InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      enabled
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      color: enabled
                          ? const Color(0xFF007A7A)
                          : AppColors.textSecondary,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Text(
                      enabled ? 'مفعّلة' : 'إيقاف',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: enabled
                            ? const Color(0xFF007A7A)
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _TimeButton(
                    label: 'وقت الفتح',
                    value: MerchantProfileFields.formatArabicWorkingPeriod(
                      openTime,
                    ),
                    enabled: enabled,
                    onTap: () => _pick(context, isOpening: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TimeButton(
                    label: 'وقت الإغلاق',
                    value: MerchantProfileFields.formatArabicWorkingPeriod(
                      closeTime,
                    ),
                    enabled: enabled,
                    onTap: () => _pick(context, isOpening: false),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeButton extends StatelessWidget {
  const _TimeButton({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF7F8FC),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value.isEmpty ? 'اختر الوقت' : value,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
