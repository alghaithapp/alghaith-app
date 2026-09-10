import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../widgets/app_image.dart';
import 'customer_car_request_form_screen.dart';

class MyCustomerCarRequestsScreen extends StatefulWidget {
  final String hubId;

  const MyCustomerCarRequestsScreen({
    super.key,
    this.hubId = 'car_request',
  });

  @override
  State<MyCustomerCarRequestsScreen> createState() =>
      _MyCustomerCarRequestsScreenState();
}

class _MyCustomerCarRequestsScreenState
    extends State<MyCustomerCarRequestsScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  String get _hubId =>
      MarketplaceCatalog.isCarRequestHub(widget.hubId)
          ? widget.hubId.trim()
          : 'car_request';

  String get _hubTitle => MarketplaceCatalog.titleForCarRequestHub(_hubId);

  Set<String> get _allowedTypeIds => MarketplaceCatalog
      .publishTypesForCarRequestHub(_hubId)
      .map((t) => t.id)
      .toSet();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await SupabaseService.loadMyCustomerCarRequestListings();
    return rows.where((row) {
      final sub =
          (row['sub_category'] ?? row['subCategory'] ?? '').toString().trim();
      return _allowedTypeIds.contains(sub);
    }).toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  String _typeTitle(String? id) {
    final match = MarketplaceCatalog.carsAllRequestPublishSubCategories
        .where((t) => t.id == id);
    return match.isEmpty ? _hubTitle : match.first.titleAr;
  }

  Future<void> _openForm([Map<String, dynamic>? existing]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CustomerCarRequestFormScreen(
          existing: existing,
          hubId: _hubId,
        ),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _delete(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الخدمة', style: TextStyle(fontFamily: 'Cairo')),
        content: const Text(
          'هل تريد حذف خدمة طلب السيارة؟',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'حذف',
              style: TextStyle(fontFamily: 'Cairo', color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await SupabaseService.deleteCustomerCarRequestListing(id);
      if (mounted) _reload();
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
              'خدماتي — $_hubTitle',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 14,
                color: Colors.white,
              ),
            ),
          ),
          Material(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => _openForm(),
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
                  final rows = snapshot.data ?? const [];
                  if (rows.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'لا توجد خدمات بعد.\nانشر خدمة طلب من زر الإضافة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                height: 1.5,
                                color: Color(0xFF6B7C80),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: () => _openForm(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text(
                                'انشر خدمة طلب',
                                style: TextStyle(fontFamily: 'Cairo'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      final id = row['id']?.toString() ?? '';
                      final name = row['name_ar']?.toString() ?? 'خدمة';
                      final sub = (row['sub_category'] ?? row['subCategory'] ?? '')
                          .toString();
                      final image = ImageStorageService.normalizeImageRef(
                        row['image']?.toString() ??
                            row['image_url']?.toString(),
                      );
                      final approved = row['is_approved'] == true ||
                          row['approval_status']?.toString() == 'approved';
                      return Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _openForm(row),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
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
                                            child: const Icon(
                                              Icons.airport_shuttle_outlined,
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
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.w900,
                                          fontSize: 14,
                                          color: Color(0xFF1A1A1A),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${_typeTitle(sub)} · ${approved ? 'معتمد' : 'بانتظار المراجعة'}',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 12,
                                          color: approved
                                              ? AppColors.success
                                              : const Color(0xFF9A6700),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed:
                                      id.isEmpty ? null : () => _delete(id),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.redAccent,
                                  ),
                                ),
                              ],
                            ),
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
