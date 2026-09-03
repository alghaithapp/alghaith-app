import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/supabase_service.dart';
import '../../../widgets/app_image.dart';
import '../beauty_publish_flow.dart';
import 'customer_beauty_form_screen.dart';

/// منشورات الصحة والجمال للزبون — قائمة بكل التخصصات المسجّلة.
class MyCustomerBeautyScreen extends StatefulWidget {
  const MyCustomerBeautyScreen({super.key});

  @override
  State<MyCustomerBeautyScreen> createState() => _MyCustomerBeautyScreenState();
}

class _MyCustomerBeautyScreenState extends State<MyCustomerBeautyScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = SupabaseService.loadMyCustomerBeautyListings();
    });
  }

  Future<void> _openForm(Map<String, dynamic> existing) async {
    final sub = (existing['service_sub_category'] ??
            existing['serviceSubCategory'] ??
            'صيدلية')
        .toString()
        .trim();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CustomerBeautyFormScreen(
          serviceSubCategory: sub.isEmpty ? 'صيدلية' : sub,
          existing: existing,
        ),
      ),
    );
    if (saved == true && mounted) _reload();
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
    if (approved || status == 'approved') return const Color(0xFF2E7D32);
    if (status == 'rejected') return const Color(0xFFC62828);
    return const Color(0xFFB57A00);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          backgroundColor: AppColors.scaffold,
          foregroundColor: const Color(0xFF0F172A),
          title: const Text(
            'منشوراتي — صحة وجمال',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final items = snap.data ?? const [];
            if (items.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'لا توجد منشورات بعد. سجّل نشاطك من قسم الصحة والجمال.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                      color: Colors.grey.shade600,
                      height: 1.5,
                    ),
                  ),
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final profile = items[index];
                final name = profile['store_name']?.toString() ??
                    profile['storeName']?.toString() ??
                    'نشاط';
                final sub = (profile['service_sub_category'] ??
                        profile['serviceSubCategory'] ??
                        '')
                    .toString();
                final image = profile['cover_image_url']?.toString() ??
                    profile['logo_image_url']?.toString();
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
                                    child: const Icon(
                                      Icons.spa_rounded,
                                      color: AppColors.primary,
                                    ),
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
                                  sub.isEmpty
                                      ? BeautyPublishFlow.entityLabel('صيدلية')
                                      : sub,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _statusLabel(profile),
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: _statusColor(profile),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 44,
                        child: OutlinedButton(
                          onPressed: () => _openForm(profile),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'تعديل',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
