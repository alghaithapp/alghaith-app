import 'package:flutter/material.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import 'doctor_working_hours_picker.dart';

class DoctorClinicFields extends StatelessWidget {
  const DoctorClinicFields({
    super.key,
    required this.specialties,
    required this.workingDays,
    required this.shifts,
    required this.onSpecialtiesChanged,
    required this.onWorkingDaysChanged,
    required this.onShiftsChanged,
  });

  final List<String> specialties;
  final List<String> workingDays;
  final DoctorShiftHours shifts;
  final ValueChanged<List<String>> onSpecialtiesChanged;
  final ValueChanged<List<String>> onWorkingDaysChanged;
  final ValueChanged<DoctorShiftHours> onShiftsChanged;

  void _toggleSpecialty(String id) {
    final next = List<String>.from(specialties);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    onSpecialtiesChanged(next);
  }

  void _toggleDay(String id) {
    final next = List<String>.from(workingDays);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    onWorkingDaysChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'التخصصات * (اختر واحداً أو أكثر)',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: null,
          decoration: InputDecoration(
            hintText: 'اختر تخصصاً...',
            hintStyle: const TextStyle(fontFamily: 'Cairo'),
            filled: true,
            fillColor: Colors.grey.shade50,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          items: MarketplaceCatalog.doctorSpecialties
              .where((item) => !specialties.contains(item))
              .map(
                (item) => DropdownMenuItem(
                  value: item,
                  child: Text(item, style: const TextStyle(fontFamily: 'Cairo')),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value == null || value.isEmpty) return;
            _toggleSpecialty(value);
          },
        ),
        if (specialties.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: specialties
                .map(
                  (id) => InputChip(
                    label: Text(
                      id,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onDeleted: () => _toggleSpecialty(id),
                    backgroundColor: const Color(0xFFE8F8D8),
                    deleteIconColor: const Color(0xFF4FA01A),
                  ),
                )
                .toList(),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'أيام التواجد في العيادة',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: MarketplaceCatalog.doctorWorkingDays.map((day) {
            final selected = workingDays.contains(day.id);
            return FilterChip(
              selected: selected,
              label: Text(
                day.labelAr,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppColors.textPrimary,
                ),
              ),
              selectedColor: const Color(0xFF16A34A),
              checkmarkColor: Colors.white,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: selected ? const Color(0xFF16A34A) : const Color(0xFFE4E7EC),
              ),
              onSelected: (_) => _toggleDay(day.id),
            );
          }).toList(),
        ),
        if (workingDays.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'أيام العمل: ${MarketplaceCatalog.doctorWorkingDays.where((d) => workingDays.contains(d.id)).map((d) => d.labelAr).join('، ')}',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        DoctorWorkingHoursPicker(value: shifts, onChanged: onShiftsChanged),
      ],
    );
  }
}
