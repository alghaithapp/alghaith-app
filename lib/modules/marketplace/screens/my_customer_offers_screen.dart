import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/extensions.dart';
import '../../../widgets/app_image.dart';
import 'customer_offer_form_screen.dart';

/// قائمة عروض الزبون: معلق / معتمد / مرفوض.
class MyCustomerOffersScreen extends StatefulWidget {
  const MyCustomerOffersScreen({super.key});

  @override
  State<MyCustomerOffersScreen> createState() => _MyCustomerOffersScreenState();
}

class _MyCustomerOffersScreenState extends State<MyCustomerOffersScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = SupabaseService.loadMyCustomerOffers();
  }

  void _reload() {
    setState(() {
      _future = SupabaseService.loadMyCustomerOffers();
    });
  }

  String _statusLabel(Map<String, dynamic> row) {
    final status =
        (row['approval_status'] ?? row['approvalStatus'] ?? '').toString().trim();
    final approved = row['is_approved'] == true || row['isApproved'] == true;
    final requestedDays = (row['offer_duration_days'] as num?)?.toInt() ??
        int.tryParse(row['offer_duration_days']?.toString() ?? '') ??
        (row['prep_minutes'] as num?)?.toInt();
    final durationHint = requestedDays == null
        ? ''
        : requestedDays == 1
            ? ' (يوم واحد)'
            : ' ($requestedDays أيام)';
    if (approved || status == 'approved') {
      final days = row['days_left'];
      if (days is num && days >= 0) {
        return 'معتمد — متبقّي ${days.round()} يوم';
      }
      return 'معتمد$durationHint';
    }
    if (status == 'rejected') return 'مرفوض';
    return 'بانتظار الموافقة$durationHint';
  }

  Color _statusColor(Map<String, dynamic> row) {
    final status =
        (row['approval_status'] ?? row['approvalStatus'] ?? '').toString().trim();
    final approved = row['is_approved'] == true || row['isApproved'] == true;
    if (approved || status == 'approved') return const Color(0xFF2E7D32);
    if (status == 'rejected') return const Color(0xFFC62828);
    return const Color(0xFFF9A825);
  }

  Future<void> _delete(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف العرض؟', style: TextStyle(fontFamily: 'Cairo')),
        content: const Text(
          'سيتم حذف العرض نهائياً.',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await SupabaseService.deleteCustomerOffer(id);
      if (!mounted) return;
      _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text(
          'عروضي',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            onPressed: () async {
              final saved = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => const CustomerOfferFormScreen(),
                ),
              );
              if (saved == true && mounted) _reload();
            },
            icon: const Icon(Icons.add_rounded),
          ),
        ],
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
                    'تعذّر تحميل عروضك',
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
          final items = snapshot.data ?? const [];
          if (items.isEmpty) {
            return const Center(
              child: Text(
                'لا توجد عروض بعد.\nانشر منتجك من الزر في شاشة العروض.',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Cairo', height: 1.5),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            color: AppColors.primary,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final row = items[index];
                final id = row['id']?.toString() ?? '';
                final name = row['name_ar']?.toString() ?? '';
                final price = (row['price'] as num?)?.toInt() ?? 0;
                final image = row['image']?.toString() ??
                    row['image_url']?.toString() ??
                    '';
                final rejection =
                    row['rejection_message_ar']?.toString().trim() ?? '';
                final statusColor = _statusColor(row);
                return Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final saved = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) =>
                              CustomerOfferFormScreen(existing: row),
                        ),
                      );
                      if (saved == true && mounted) _reload();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 72,
                              height: 72,
                              child: AppImage(
                                imageData: image.isEmpty ? null : image,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${price.toLocaleString()} د.ع',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _statusLabel(row),
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    color: statusColor,
                                  ),
                                ),
                                if (rejection.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    rejection,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      color: Color(0xFFC62828),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: id.isEmpty ? null : () => _delete(id),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: Color(0xFFC62828),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
