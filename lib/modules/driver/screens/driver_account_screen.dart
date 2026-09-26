import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/data/iraq_admin_areas.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/app_provider.dart';
import '../../../providers/app_shell_context.dart';
import '../providers/driver_provider_context.dart';
import '../services/driver_service.dart';
import '../../taxi/providers/taxi_provider.dart';
import '../../../utils/account_role_switch.dart';
import '../../../utils/driver_profile_fields.dart';
import '../../common/screens/notifications_screen.dart';
import '../../merchant/screens/merchant_chat_inbox_screen.dart';
import '../../chat/services/chat_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import 'driver_shared_widgets.dart';

class DriverAccountScreen extends StatefulWidget {
  const DriverAccountScreen({super.key});

  @override
  State<DriverAccountScreen> createState() => _DriverAccountScreenState();
}

class _DriverAccountScreenState extends State<DriverAccountScreen> {
  @override
  Widget build(BuildContext context) {
    final driver = context.watchDriverProvider();
    final app = context.read<AppProvider>();
    final shell = context.watchShellProvider();
    final profile = driver.driverProfile ?? const {};
    const typeLabel = 'سائق';
    final isAvailable = profile['available'] as bool? ?? true;
    final taxi = context.watch<TaxiProvider>();
    final frozen = taxi.isDriverPenaltyFrozen;
    final remainingMinutes = (() {
      final raw = taxi.driverPenaltyStatus?['remainingMs'];
      final ms = raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
      return (ms / 60000).ceil().clamp(1, 999);
    })();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (frozen)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFFCDD2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.block_rounded, color: Color(0xFFC62828)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'حسابك محظور مؤقتاً بسبب 3 عقوبات إلغاء خلال يوم واحد.\n'
                    'يمكنك استقبال طلبات الزبائن بعد حوالي $remainingMinutes دقيقة.',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB71C1C),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF111111), Color(0xFF2E2E2E)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              DrvAvatar(
                imageRef: profile['profileImage'] as String?,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'حساب السائق',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'Cairo',
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'توصيل الطلبات والمطاعم',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontFamily: 'Cairo',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isAvailable
                            ? Colors.green.withValues(alpha: 0.16)
                            : Colors.red.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isAvailable ? 'متاح' : 'غير متاح',
                        style: TextStyle(
                          color: isAvailable
                              ? Colors.greenAccent
                              : Colors.redAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: DrvImageCard(
                title: 'الصورة الشخصية',
                imageRef: profile['profileImage'] as String?,
                icon: Icons.person,
                onTap: () => _showEditProfileSheet(context),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DrvImageCard(
                title: 'صورة السيارة',
                imageRef: profile['carImage'] as String?,
                icon: Icons.directions_car,
                onTap: () => _showEditProfileSheet(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          value: isAvailable,
          onChanged: (value) => driver.setDriverAvailability(value),
          activeThumbColor: AppColors.accent,
          tileColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text(
            'التوفر',
            style: TextStyle(
                fontFamily: 'Cairo', fontWeight: FontWeight.w900),
          ),
          subtitle: Text(
            isAvailable
                ? 'تستقبل الطلبات الآن'
                : 'مؤقتًا لا تستقبل الطلبات',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: CupertinoButton(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(18),
            onPressed: () => showRoleSwitcher(context, app),
            child: const Text(
              'تبديل بين الحسابات',
              style: TextStyle(
                  fontFamily: 'Cairo', fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // ── المحادثات والإشعارات (أسفل بطاقة التوفر وفوق الاسم) ──
        ListTile(
          tileColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          leading: const Icon(Icons.chat_bubble_outline, color: AppColors.primary),
          title: const Text(
            'المحادثات',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: const Text(
            'محادثات الزبائن والرحلات',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
          ),
          trailing: FutureBuilder<int>(
            future: ChatService.fetchUnreadCount(),
            builder: (context, snapshot) {
              final count = snapshot.data ?? 0;
              if (count <= 0) return const SizedBox.shrink();
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              );
            },
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ChatInboxScreen()),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          tileColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          leading:
              const Icon(Icons.notifications_outlined, color: AppColors.accent),
          title: const Text(
            'الإشعارات',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
            ),
          ),
          trailing: shell.unreadNotificationCount > 0
              ? CircleAvatar(
                  radius: 12,
                  backgroundColor: const Color(0xFFF01008),
                  child: Text(
                    '${shell.unreadNotificationCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              : null,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NotificationsScreen()),
          ),
        ),
        const SizedBox(height: 12),
        DrvInfoTile(label: 'الاسم', value: '${profile['name'] ?? '-'}'),
        DrvInfoTile(label: 'الهاتف', value: '${profile['phone'] ?? '-'}'),
        DrvInfoTile(label: 'نوع الحساب', value: typeLabel),
        DrvInfoTile(label: 'السيارة', value: '${profile['vehicle'] ?? '-'}'),
        DrvInfoTile(label: 'اللوحة', value: '${profile['plate'] ?? '-'}'),
        DrvInfoTile(
          label: 'المحافظة',
          value: DriverProfileFields.governorate(profile).isNotEmpty
              ? DriverProfileFields.governorate(profile)
              : '-',
        ),
        DrvInfoTile(
          label: 'القضاء',
          value: DriverProfileFields.district(profile).isNotEmpty
              ? DriverProfileFields.district(profile)
              : '-',
        ),
        DrvInfoTile(
          label: 'الناحية / الريف',
          value: DriverProfileFields.locality(profile).isNotEmpty
              ? DriverProfileFields.locality(profile)
              : (profile['area']?.toString().trim().isNotEmpty == true
                  ? '${profile['area']}'
                  : '-'),
        ),
        if ((profile['notes'] as String?)?.isNotEmpty ?? false)
          DrvInfoTile(
            label: 'ملاحظات',
            value: '${profile['notes']}',
          ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: CupertinoButton(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(18),
            onPressed: () => _showEditProfileSheet(context),
            child: const Text(
              'تعديل الحساب',
              style: TextStyle(
                  fontFamily: 'Cairo', fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: CupertinoButton(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(18),
            onPressed: () => app.resetAll(),
            child: const Text(
              'تسجيل الخروج',
              style: TextStyle(
                  fontFamily: 'Cairo', fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showEditProfileSheet(BuildContext context) async {
    final driver = context.read<DriverService>();
    final app = context.read<AppProvider>();
    final profile = driver.driverProfile ?? const {};
    final nameController =
        TextEditingController(text: '${profile['name'] ?? ''}');
    final phoneController =
        TextEditingController(text: '${profile['phone'] ?? ''}');
    final vehicleController =
        TextEditingController(text: '${profile['vehicle'] ?? ''}');
    final plateController =
        TextEditingController(text: '${profile['plate'] ?? ''}');
    final notesController =
        TextEditingController(text: '${profile['notes'] ?? ''}');
    String? profileImage = profile['profileImage'] as String?;
    String? carImage = profile['carImage'] as String?;
    bool isAvailable = profile['available'] as bool? ?? true;
    final savedGov = IraqAdminAreas.governorateByName(
      DriverProfileFields.governorate(profile),
    );
    String? selectedGovernorateId = savedGov?.id;
    final savedDistrict = savedGov == null
        ? null
        : IraqAdminAreas.districtById(
            savedGov,
            DriverProfileFields.district(profile),
          );
    String? selectedDistrictId = savedDistrict?.id;
    final savedLocality = savedDistrict == null
        ? null
        : IraqAdminAreas.localityById(
            savedDistrict,
            DriverProfileFields.locality(profile),
          );
    String? selectedLocalityId = savedLocality?.id;
    var isSaving = false;

    Future<String?> pickAndUploadImage() async {
      final picker = ImagePicker();
      final picked =
          await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
      if (picked == null) return null;
      if (!context.mounted) return null;
      return app.uploadImage(File(picked.path));
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final gov = IraqAdminAreas.governorateById(selectedGovernorateId);
            final district = gov == null
                ? null
                : IraqAdminAreas.districtById(gov, selectedDistrictId);
            final localities = district?.localities ?? const <IraqLocality>[];
            return PopScope(
              canPop: !isSaving,
              child: DraggableScrollableSheet(
              initialChildSize: 0.92,
              minChildSize: 0.7,
              maxChildSize: 0.98,
              builder: (context, scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFFF4F4F6),
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    children: [
                      Center(
                        child: Container(
                          width: 54,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'تعديل ملف السائق',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'Cairo',
                        ),
                      ),
                      const SizedBox(height: 14),
                      DrvImageCard(
                        title: 'الصورة الشخصية',
                        imageRef: profileImage,
                        icon: Icons.person,
                        onTap: () async {
                          final url = await pickAndUploadImage();
                          if (url != null) {
                            setSheetState(() => profileImage = url);
                          }
                        },
                        onRemove: () =>
                            setSheetState(() => profileImage = null),
                      ),
                      const SizedBox(height: 12),
                      DrvImageCard(
                        title: 'صورة السيارة',
                        imageRef: carImage,
                        icon: Icons.directions_car,
                        onTap: () async {
                          final url = await pickAndUploadImage();
                          if (url != null) {
                            setSheetState(() => carImage = url);
                          }
                        },
                        onRemove: () => setSheetState(() => carImage = null),
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        value: isAvailable,
                        onChanged: (value) =>
                            setSheetState(() => isAvailable = value),
                        title: Text(
                          'متاح / غير متاح',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        subtitle: Text(
                          isAvailable ? 'تستقبل الطلبات' : 'مؤقتًا غير متصل',
                          style: const TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                      _editField('الاسم الكامل', nameController),
                      _editField('رقم الهاتف', phoneController),
                      _editField('نوع السيارة', vehicleController),
                      _editField('رقم اللوحة', plateController),
                      const SizedBox(height: 4),
                      Text(
                        'منطقة التواجد',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: IraqAdminAreas.governorates
                                .any((g) => g.id == selectedGovernorateId)
                            ? selectedGovernorateId
                            : null,
                        items: IraqAdminAreas.governorates
                            .map(
                              (g) => DropdownMenuItem(
                                value: g.id,
                                child: Text(
                                  g.nameAr,
                                  style: const TextStyle(fontFamily: 'Cairo'),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          setSheetState(() {
                            selectedGovernorateId = value;
                            selectedDistrictId = null;
                            selectedLocalityId = null;
                          });
                        },
                        decoration: InputDecoration(
                          labelText: 'المحافظة',
                          labelStyle: const TextStyle(fontFamily: 'Cairo'),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: (gov?.districts ?? const [])
                                .any((d) => d.id == selectedDistrictId)
                            ? selectedDistrictId
                            : null,
                        items: (gov?.districts ?? const [])
                            .map(
                              (d) => DropdownMenuItem(
                                value: d.id,
                                enabled: d.selectable,
                                child: Text(
                                  d.selectable
                                      ? d.nameAr
                                      : '${d.nameAr} (قريباً)',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    color: d.selectable
                                        ? null
                                        : const Color(0xFF9CA3AF),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: selectedGovernorateId == null
                            ? null
                            : (value) {
                                setSheetState(() {
                                  selectedDistrictId = value;
                                  selectedLocalityId = null;
                                });
                              },
                        decoration: InputDecoration(
                          labelText: 'القضاء',
                          labelStyle: const TextStyle(fontFamily: 'Cairo'),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: localities.any((l) => l.id == selectedLocalityId)
                            ? selectedLocalityId
                            : null,
                        items: localities
                            .map(
                              (l) => DropdownMenuItem(
                                value: l.id,
                                enabled: l.selectable,
                                child: Text(
                                  l.selectable
                                      ? l.nameAr
                                      : '${l.nameAr} (قريباً)',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    color: l.selectable
                                        ? null
                                        : const Color(0xFF9CA3AF),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: selectedDistrictId == null
                            ? null
                            : (value) {
                                setSheetState(() => selectedLocalityId = value);
                              },
                        decoration: InputDecoration(
                          labelText: 'الناحية / الريف',
                          labelStyle: const TextStyle(fontFamily: 'Cairo'),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _editField('ملاحظات', notesController, maxLines: 3),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: CupertinoButton(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(18),
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  final selectedGovernorate =
                                      IraqAdminAreas.governorateById(
                                    selectedGovernorateId,
                                  );
                                  final selectedDistrict =
                                      selectedGovernorate == null
                                          ? null
                                          : IraqAdminAreas.districtById(
                                              selectedGovernorate,
                                              selectedDistrictId,
                                            );
                                  final selectedLocality =
                                      selectedDistrict == null
                                          ? null
                                          : IraqAdminAreas.localityById(
                                              selectedDistrict,
                                              selectedLocalityId,
                                            );
                                  if (selectedGovernorate == null ||
                                      selectedDistrict == null ||
                                      !selectedDistrict.selectable ||
                                      selectedLocality == null ||
                                      !selectedLocality.selectable) {
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'اختر منطقة متاحة: الصويرة أو المزرعة أو التنمية',
                                          style: TextStyle(fontFamily: 'Cairo'),
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  setSheetState(() => isSaving = true);
                                  try {
                                    await driver.setDriverProfile({
                                      'type': 'taxi',
                                      'services': {
                                        'taxi': true,
                                        'delivery': false,
                                      },
                                      'name': nameController.text.trim(),
                                      'phone': phoneController.text.trim(),
                                      'vehicle': vehicleController.text.trim(),
                                      'plate': plateController.text.trim(),
                                      'governorate':
                                          selectedGovernorate.nameAr,
                                      'district': selectedDistrict.nameAr,
                                      'locality': selectedLocality.nameAr,
                                      'city': selectedDistrict.nameAr,
                                      'area': IraqAdminAreas.formatWorkArea(
                                        districtNameAr:
                                            selectedDistrict.nameAr,
                                        localityNameAr:
                                            selectedLocality.nameAr,
                                      ),
                                      'notes': notesController.text.trim(),
                                      'available': isAvailable,
                                      'profileImage': profileImage,
                                      'carImage': carImage,
                                    });
                                  } catch (error) {
                                    if (!context.mounted) return;
                                    setSheetState(() => isSaving = false);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'تعذر حفظ التعديلات. تحقق من اتصالك ثم أعد المحاولة.',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                          ),
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  if (context.mounted) {
                                    Navigator.pop(sheetContext);
                                  }
                                },
                          child: isSaving
                              ? const CupertinoActivityIndicator(
                                  color: Colors.white,
                                )
                              : const Text(
                                  'حفظ التعديلات',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            );
          },
        );
      },
    );

    nameController.dispose();
    phoneController.dispose();
    vehicleController.dispose();
    plateController.dispose();
    notesController.dispose();
  }

  Widget _editField(String label, TextEditingController controller,
      {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class DrvAvatar extends StatelessWidget {
  final String? imageRef;

  const DrvAvatar({required this.imageRef});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: ClipOval(
        child: AppImage(
          imageData: imageRef,
        ),
      ),
    );
  }
}

class DrvImageCard extends StatelessWidget {
  final String title;
  final String? imageRef;
  final IconData icon;
  final VoidCallback onTap;

  /// عند تمريره يظهر زر حذف الصورة المرفوعة.
  final VoidCallback? onRemove;

  const DrvImageCard({
    required this.title,
    required this.imageRef,
    required this.icon,
    required this.onTap,
    this.onRemove,
  });

  bool get _hasImage => (imageRef ?? '').trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: AppImage(
                  imageData: imageRef,
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.camera_alt_rounded, size: 18),
              ),
            ),
            if (_hasImage && onRemove != null)
              Positioned(
                top: 12,
                left: 12,
                child: ImageRemoveButton(onRemove: onRemove!),
              ),
          ],
        ),
      ),
    );
  }
}
