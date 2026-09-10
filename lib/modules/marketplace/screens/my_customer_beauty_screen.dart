import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../widgets/app_image.dart';
import '../beauty_publish_flow.dart';
import 'customer_beauty_form_screen.dart';
import 'customer_doctor_form_screen.dart';
import 'customer_lab_form_screen.dart';
import 'customer_pharmacy_form_screen.dart';
import 'customer_salon_form_screen.dart';

/// منشورات الصحة والجمال للزبون — قائمة بكل التخصصات المسجّلة.
class MyCustomerBeautyScreen extends StatefulWidget {
  final String? serviceSubCategoryFilter;
  final String? titleAr;

  const MyCustomerBeautyScreen({
    super.key,
    this.serviceSubCategoryFilter,
    this.titleAr,
  });

  @override
  State<MyCustomerBeautyScreen> createState() => _MyCustomerBeautyScreenState();
}

class _MyCustomerBeautyScreenState extends State<MyCustomerBeautyScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  String get _filter => (widget.serviceSubCategoryFilter ?? '').trim();
  bool get _isDoctorsOnly => _filter == 'أطباء وعيادات';

  String get _title {
    final custom = widget.titleAr?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return 'منشوراتي — صحة وجمال';
  }

  String get _emptyMessage {
    switch (_filter) {
      case 'أطباء وعيادات':
        return 'لا يوجد تسجيل طبيب أو عيادة بعد.\nسجّل من زر الإضافة.';
      case 'صيدلية':
        return 'لا يوجد تسجيل صيدلية بعد.\nسجّل صيدليتك من زر الإضافة.';
      case 'مختبرات طبية':
        return 'لا يوجد تسجيل مختبر بعد.\nسجّل مختبرك من زر الإضافة.';
      case 'صالون نسائي':
      case 'صالون رجالي':
        return 'لا يوجد تسجيل صالون بعد.\nسجّل صالونك من زر الإضافة.';
      default:
        return 'لا توجد منشورات بعد.\nسجّل نشاطك من زر الإضافة.';
    }
  }

  String get _emptyCtaLabel {
    switch (_filter) {
      case 'أطباء وعيادات':
        return 'سجّل طبيب أو عيادة';
      case 'صيدلية':
        return 'سجّل صيدلية';
      case 'مختبرات طبية':
        return 'سجّل مختبر';
      case 'صالون نسائي':
      case 'صالون رجالي':
        return 'سجّل صالون';
      default:
        return 'سجّل نشاطاً';
    }
  }

  IconData get _placeholderIcon {
    switch (_filter) {
      case 'أطباء وعيادات':
        return Icons.medical_services_outlined;
      case 'صيدلية':
        return Icons.local_pharmacy_outlined;
      case 'مختبرات طبية':
        return Icons.science_outlined;
      case 'صالون نسائي':
      case 'صالون رجالي':
        return Icons.content_cut_rounded;
      default:
        return Icons.spa_rounded;
    }
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = SupabaseService.loadMyCustomerBeautyListings().then((rows) {
        if (_filter.isEmpty) return rows;
        return rows.where((row) {
          final sub = (row['service_sub_category'] ??
                  row['serviceSubCategory'] ??
                  '')
              .toString()
              .trim();
          return sub == _filter;
        }).toList();
      });
    });
  }

  Future<void> _openNew() async {
    final sub = _filter.isEmpty ? 'صيدلية' : _filter;
    final saved = await BeautyPublishFlow.open(
      context,
      serviceSubCategory: sub,
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _openForm(Map<String, dynamic> existing) async {
    final sub = (existing['service_sub_category'] ??
            existing['serviceSubCategory'] ??
            'صيدلية')
        .toString()
        .trim();
    final category = sub.isEmpty ? 'صيدلية' : sub;
    final isSalon = category == 'صالون نسائي' || category == 'صالون رجالي';
    final isPharmacy = category == 'صيدلية';
    final isDoctor = category == 'أطباء وعيادات';
    final isLab = category == 'مختبرات طبية';
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) {
          if (isSalon) {
            return CustomerSalonFormScreen(
              serviceSubCategory: category,
              existing: existing,
            );
          }
          if (isPharmacy) {
            return CustomerPharmacyFormScreen(existing: existing);
          }
          if (isDoctor) {
            return CustomerDoctorFormScreen(existing: existing);
          }
          if (isLab) {
            return CustomerLabFormScreen(existing: existing);
          }
          return CustomerBeautyFormScreen(
            serviceSubCategory: category,
            existing: existing,
          );
        },
      ),
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _deleteListing(Map<String, dynamic> profile) async {
    final sub = (profile['service_sub_category'] ??
            profile['serviceSubCategory'] ??
            '')
        .toString()
        .trim();
    if (sub.isEmpty) {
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

    final name = profile['store_name']?.toString() ??
        profile['storeName']?.toString() ??
        sub;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'حذف المنشور',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        content: Text(
          'هل تريد حذف «$name» نهائياً؟\nلن يظهر للزبائن بعد الحذف.',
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
      await SupabaseService.deleteCustomerBeauty(subCategory: sub);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم حذف المنشور.',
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

  String _statusLabel(Map<String, dynamic> profile) {
    final status =
        (profile['approval_status'] ?? profile['approvalStatus'] ?? '')
            .toString();
    final approved =
        profile['is_approved'] == true || profile['isApproved'] == true;
    if (approved || status == 'approved') return 'معتمد — يظهر للزبائن';
    if (status == 'rejected') return 'مرفوض';
    return 'بانتظار موافقة الإدارة';
  }

  Color _statusColor(Map<String, dynamic> profile) {
    final status =
        (profile['approval_status'] ?? profile['approvalStatus'] ?? '')
            .toString();
    final approved =
        profile['is_approved'] == true || profile['isApproved'] == true;
    if (approved || status == 'approved') return AppColors.success;
    if (status == 'rejected') return const Color(0xFFC62828);
    return const Color(0xFF9A6700);
  }

  String _subtitle(Map<String, dynamic> profile) {
    final sub = (profile['service_sub_category'] ??
            profile['serviceSubCategory'] ??
            '')
        .toString()
        .trim();
    if (_isDoctorsOnly) {
      return BeautyPublishFlow.entityLabel(
        sub.isEmpty ? 'أطباء وعيادات' : sub,
        listingKind: (profile['listingKind'] ?? profile['listing_kind'] ?? '')
            .toString(),
      );
    }
    if (sub.isEmpty) return BeautyPublishFlow.entityLabel('صيدلية');
    return sub;
  }

  Widget _buildNav(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14, top + 10, 14, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF58B810), Color(0xFF4FA01A)],
        ),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => Navigator.of(context).maybePop(),
              borderRadius: BorderRadius.circular(12),
              child: const SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              _title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: Colors.white,
              ),
            ),
          ),
          Material(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: _openNew,
              borderRadius: BorderRadius.circular(12),
              child: const SizedBox(
                width: 38,
                height: 38,
                child: Icon(Icons.add_rounded, color: Colors.white, size: 22),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        body: Column(
          children: [
            _buildNav(context),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CupertinoActivityIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: _reload,
                        child: const Text(
                          'تعذّر التحميل — أعد المحاولة',
                          style: TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                    );
                  }
                  final items = snapshot.data ?? const [];
                  if (items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _emptyMessage,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                height: 1.5,
                                color: Color(0xFF6B7C80),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _openNew,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                              ),
                              child: Text(
                                _emptyCtaLabel,
                                style: const TextStyle(fontFamily: 'Cairo'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final profile = items[index];
                      final name = profile['store_name']?.toString() ??
                          profile['storeName']?.toString() ??
                          'نشاط';
                      final image = ImageStorageService.normalizeImageRef(
                        profile['cover_image_url']?.toString() ??
                            profile['logo_image_url']?.toString() ??
                            profile['coverImageUrl']?.toString() ??
                            profile['logoImageUrl']?.toString(),
                      );
                      final statusColor = _statusColor(profile);
                      return Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => _openForm(profile),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: SizedBox(
                                          width: 72,
                                          height: 72,
                                          child: image == null || image.isEmpty
                                              ? Container(
                                                  color: const Color(0xFFEEF2F4),
                                                  child: Icon(
                                                    _placeholderIcon,
                                                    color: AppColors.primary,
                                                  ),
                                                )
                                              : AppImage(
                                                  imageData: image,
                                                  fit: BoxFit.cover,
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontFamily: 'Cairo',
                                                fontWeight: FontWeight.w900,
                                                fontSize: 14,
                                                color: Color(0xFF1A1A1A),
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${_subtitle(profile)} · ${_statusLabel(profile)}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 12,
                                                color: statusColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'حذف',
                                onPressed: () => _deleteListing(profile),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: Colors.redAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
