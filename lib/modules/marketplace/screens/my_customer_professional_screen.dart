import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../widgets/app_image.dart';
import 'customer_professional_form_screen.dart';

/// ملفات المهني للزبون — قائمة بكل التخصصات المسجّلة.
class MyCustomerProfessionalScreen extends StatefulWidget {
  const MyCustomerProfessionalScreen({super.key});

  @override
  State<MyCustomerProfessionalScreen> createState() =>
      _MyCustomerProfessionalScreenState();
}

class _MyCustomerProfessionalScreenState
    extends State<MyCustomerProfessionalScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = SupabaseService.loadMyCustomerProfessionalProfiles();
    });
  }

  Future<void> _openForm(Map<String, dynamic>? existing) async {
    final initialProfessionId = existing == null
        ? null
        : (existing['professional_category_id'] ??
                existing['service_sub_category'] ??
                (existing['professional_info'] is Map
                    ? (existing['professional_info'] as Map)['professionId']
                    : null))
            ?.toString()
            .trim();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CustomerProfessionalFormScreen(
          existing: existing,
          initialProfessionId: initialProfessionId?.isNotEmpty == true
              ? initialProfessionId
              : null,
        ),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  String? _professionIdOf(Map<String, dynamic> profile) {
    final fromFields = (profile['professional_category_id'] ??
            profile['service_sub_category'] ??
            '')
        .toString()
        .trim();
    if (fromFields.isNotEmpty) return fromFields;
    final info = profile['professional_info'] ?? profile['professionalInfo'];
    if (info is Map) {
      final id = info['professionId']?.toString().trim();
      if (id != null && id.isNotEmpty) return id;
    }
    return null;
  }

  Future<void> _deleteProfile(Map<String, dynamic> profile) async {
    final professionId = _professionIdOf(profile);
    if (professionId == null || professionId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر تحديد التخصص للحذف.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'حذف الملف المهني',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        content: Text(
          'هل تريد حذف ملف «${_professionLabel(profile)}» نهائياً؟\nلن يظهر في دليل المهنيين بعد الحذف.',
          style: const TextStyle(fontFamily: 'Cairo', height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'حذف',
              style: TextStyle(fontFamily: 'Cairo', color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await SupabaseService.deleteCustomerProfessionalProfile(
        professionId: professionId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم حذف الملف المهني.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        _reload();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  String _professionLabel(Map<String, dynamic> profile) {
    final info = profile['professional_info'] ?? profile['professionalInfo'];
    if (info is Map) {
      final ar = info['professionNameAr']?.toString().trim();
      if (ar != null && ar.isNotEmpty) return ar;
    }
    final id = (profile['professional_category_id'] ??
            profile['service_sub_category'] ??
            '')
        .toString()
        .trim();
    if (id.isEmpty) return 'مهني';
    return DummyData.professionalsSubCategories
            .where((p) => p.id == id)
            .map((p) => p.titleAr)
            .firstOrNull ??
        id;
  }

  String _statusLabel(Map<String, dynamic> profile) {
    final status =
        (profile['approval_status'] ?? profile['approvalStatus'] ?? '').toString();
    final approved =
        profile['is_approved'] == true || profile['isApproved'] == true;
    if (approved || status == 'approved') return 'معتمد — يظهر في الدليل';
    if (status == 'rejected') return 'مرفوض';
    return 'بانتظار موافقة الإدارة';
  }

  Color _statusColor(Map<String, dynamic> profile) {
    final status =
        (profile['approval_status'] ?? profile['approvalStatus'] ?? '').toString();
    final approved =
        profile['is_approved'] == true || profile['isApproved'] == true;
    if (approved || status == 'approved') return const Color(0xFF2E7D32);
    if (status == 'rejected') return const Color(0xFFC62828);
    return const Color(0xFFB57A00);
  }

  Widget _profileCard(Map<String, dynamic> profile) {
    final info = profile['professional_info'] ?? profile['professionalInfo'];
    final infoMap =
        info is Map ? Map<String, dynamic>.from(info) : <String, dynamic>{};
    final name = infoMap['name']?.toString() ??
        profile['store_name']?.toString() ??
        'مهني';
    final image = infoMap['profileImageBase64']?.toString() ??
        profile['profile_image_base64']?.toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: (image ?? '').isNotEmpty
                    ? AppImage(
                        imageData: image,
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: 72,
                        height: 72,
                        color: const Color(0xFFE8EEF0),
                        child: const Icon(Icons.person, color: AppColors.primary),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _professionLabel(profile),
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _statusColor(profile).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _statusLabel(profile),
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                color: _statusColor(profile),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    onPressed: () => _openForm(profile),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'تعديل الملف',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 46,
                width: 46,
                child: OutlinedButton(
                  onPressed: () => _deleteProfile(profile),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Color(0xFFFFCDD2)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: EdgeInsets.zero,
                  ),
                  child: const Icon(Icons.delete_outline_rounded),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: const Text(
          'ملفاتي المهنية',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CupertinoActivityIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'تعذّر تحميل ملفاتك',
                    style: TextStyle(fontFamily: 'Cairo'),
                  ),
                  TextButton(
                    onPressed: _reload,
                    child: const Text(
                      'إعادة المحاولة',
                      style: TextStyle(fontFamily: 'Cairo'),
                    ),
                  ),
                ],
              ),
            );
          }

          final profiles = snapshot.data ?? const [];
          if (profiles.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'لا يوجد ملف مهني بعد.\nانشر ملفك من زر «سجّل كمهني» في أي قسم مهني.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'Cairo', height: 1.6),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => _openForm(null),
                      child: const Text(
                        'نشر ملف مهني',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F4F8),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'لديك ${profiles.length} ${profiles.length == 1 ? 'ملف' : 'ملفات'} مهنية. '
                  'يمكنك التسجيل في أكثر من قسم — كل تخصص له ملف مستقل.',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    height: 1.5,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
              ...profiles.map(_profileCard),
            ],
          );
        },
      ),
    );
  }
}
