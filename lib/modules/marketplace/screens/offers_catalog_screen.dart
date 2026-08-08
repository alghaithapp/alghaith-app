import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../providers/customer_provider_context.dart';
import '../services/customer_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/catalog_contact_buttons.dart';
import 'product_details_screen.dart';
import 'shopping_shared_widgets.dart';

enum _OffersSortChip { all, highestDiscount, newest }

class OffersCatalogScreen extends StatefulWidget {
  final bool hideBack;
  const OffersCatalogScreen({super.key, this.hideBack = false});

  @override
  State<OffersCatalogScreen> createState() => _OffersCatalogScreenState();
}

class _OffersCatalogScreenState extends State<OffersCatalogScreen> {
  final TextEditingController _searchController = TextEditingController();
  late Future<List<_OfferItem>> _futureOffers;
  String _query = '';
  bool _searchOpen = false;
  _OffersSortChip _chip = _OffersSortChip.all;

  @override
  void initState() {
    super.initState();
    _futureOffers = _loadOffers();
  }

  Future<List<_OfferItem>> _loadOffers() async {
    final rows = await SupabaseService.loadOffersCatalog();
    if (!mounted) return const [];
    final customer = context.read<CustomerService>();
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    return rows.map((row) {
      final item = customer.catalogItemFromRow(row);
      final original = (row['original_price'] as num?)?.toInt() ?? item.price;
      final discounted =
          (row['discounted_price'] as num?)?.toInt() ?? item.price;
      final discount = (row['offer_discount_percent'] as num?)?.toInt() ??
          (original > 0
              ? (((original - discounted) / original) * 100).round()
              : 0);
      final offerTitle = row['offer_title_ar']?.toString() ?? '';
      final endRaw = row['offer_end_date']?.toString().trim() ?? '';
      final endDate = DateTime.tryParse(endRaw);
      int? daysLeft;
      if (endDate != null) {
        final endOnly =
            DateTime(endDate.year, endDate.month, endDate.day);
        daysLeft = endOnly.difference(todayOnly).inDays;
      }
      return _OfferItem(
        item: item.copyWith(price: discounted),
        originalPrice: original,
        discountPercent: discount,
        offerTitle: offerTitle,
        endDate: endRaw,
        daysLeft: daysLeft,
      );
    }).where((entry) {
      // حماية إضافية: أخفِ ما انتهى حتى لو وصل من الـ API
      if (entry.daysLeft != null && entry.daysLeft! < 0) return false;
      return true;
    }).toList();
  }

  void _reload() {
    setState(() {
      _futureOffers = _loadOffers();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_OfferItem> _visible(List<_OfferItem> items) {
    final q = _query.trim().toLowerCase();
    var list = items;
    if (q.isNotEmpty) {
      list = list
          .where(
            (entry) =>
                entry.item.nameAr.toLowerCase().contains(q) ||
                entry.offerTitle.toLowerCase().contains(q) ||
                (entry.item.merchantStoreName ?? '')
                    .toLowerCase()
                    .contains(q),
          )
          .toList();
    }
    switch (_chip) {
      case _OffersSortChip.highestDiscount:
        list = [...list]..sort(
            (a, b) => b.discountPercent.compareTo(a.discountPercent),
          );
        break;
      case _OffersSortChip.newest:
        list = [...list]..sort((a, b) {
            final ae = a.endDate;
            final be = b.endDate;
            return be.compareTo(ae);
          });
        break;
      case _OffersSortChip.all:
        break;
    }
    return list;
  }

  Widget _buildChip(String label, _OffersSortChip value) {
    final selected = _chip == value;
    return GestureDetector(
      onTap: () => setState(() => _chip = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.primary,
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: selected ? Colors.white : AppColors.primary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customer = context.watchCustomerProvider();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: SizedBox(
                  height: 52,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 52),
                        child: Text(
                          'العروض والخصومات',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          ShopBackButton(
                            hide: widget.hideBack,
                            onPrimary: true,
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () => setState(() {
                              _searchOpen = !_searchOpen;
                              if (!_searchOpen) {
                                _searchController.clear();
                                _query = '';
                              }
                            }),
                            icon: Icon(
                              _searchOpen
                                  ? Icons.close_rounded
                                  : Icons.search_rounded,
                              color: AppColors.accent,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                style: const TextStyle(fontFamily: 'Cairo'),
                decoration: InputDecoration(
                  hintText: 'ابحث في العروض...',
                  hintStyle: const TextStyle(fontFamily: 'Cairo'),
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: const Icon(Icons.search_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                  ),
                ),
              ),
            ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              children: [
                _buildChip('الكل', _OffersSortChip.all),
                _buildChip('أعلى خصم', _OffersSortChip.highestDiscount),
                _buildChip('الأحدث', _OffersSortChip.newest),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<_OfferItem>>(
              future: _futureOffers,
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
                          'تعذّر تحميل العروض',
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

                final items = _visible(snapshot.data ?? const []);
                if (items.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.local_offer_outlined,
                            size: 56,
                            color: AppColors.primary.withValues(alpha: 0.35),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _query.trim().isNotEmpty
                                ? 'لا توجد نتائج'
                                : 'لا توجد عروض نشطة حاليًا',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (_query.trim().isEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'ستظهر هنا عروض التجار طوال مدة الأيام التي حددوها',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  color: AppColors.primary,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final entry = items[index];
                      return _OfferCard(
                        entry: entry,
                        isFavorite: customer.isFavoriteId(entry.item.id),
                        onOpen: () => Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) => ProductDetailsScreen(
                              item: entry.item,
                              footer: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (entry.offerTitle.isNotEmpty)
                                    Text(
                                      entry.offerTitle,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.accent,
                                      ),
                                    ),
                                  if (entry.originalPrice > entry.item.price)
                                    Text(
                                      'السعر قبل الخصم: ${entry.originalPrice.toLocaleString()} د.ع',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        color: CupertinoColors.systemGrey,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                  if (entry.expiryLabel != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      entry.expiryLabel!,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  CatalogContactButtons(
                                    item: entry.item,
                                    inquiryMessage:
                                        'مرحبًا، أريد الاستفسار عن العرض: ${entry.offerTitle.isNotEmpty ? entry.offerTitle : entry.item.nameAr}',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        onToggleFavorite: () {
                          if (!GuestGate.requireAccount(
                            context,
                            message: 'سجّل دخولك لإضافة العروض إلى المفضلة.',
                          )) {
                            return;
                          }
                          customer.toggleFavoriteItem(entry.item);
                        },
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _OfferItem {
  final ListItem item;
  final int originalPrice;
  final int discountPercent;
  final String offerTitle;
  final String endDate;
  final int? daysLeft;

  const _OfferItem({
    required this.item,
    required this.originalPrice,
    required this.discountPercent,
    required this.offerTitle,
    required this.endDate,
    required this.daysLeft,
  });

  String get displayTitle =>
      offerTitle.trim().isNotEmpty ? offerTitle.trim() : item.nameAr;

  String? get expiryLabel {
    final left = daysLeft;
    if (left == null) return null;
    if (left <= 0) return 'ينتهي اليوم';
    if (left == 1) return 'ينتهي غداً';
    if (left <= 3) return 'ينتهي قريباً · متبقي $left أيام';
    return 'متبقي $left يوم';
  }
}

class _OfferCard extends StatelessWidget {
  final _OfferItem entry;
  final bool isFavorite;
  final VoidCallback onOpen;
  final VoidCallback onToggleFavorite;

  const _OfferCard({
    required this.entry,
    required this.isFavorite,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final item = entry.item;
    final store = (item.merchantStoreName ?? '').trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              entry.displayTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                                color: AppColors.primary,
                                height: 1.25,
                              ),
                            ),
                          ),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: onToggleFavorite,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 4,
                                ),
                                child: Icon(
                                  isFavorite
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  color: isFavorite
                                      ? const Color(0xFFE53935)
                                      : AppColors.accent,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey.shade600,
                          ),
                          children: const [
                            TextSpan(text: 'عرض'),
                            TextSpan(
                              text: ' • ',
                              style: TextStyle(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            TextSpan(text: 'العروض والخصومات'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            '${item.price.toLocaleString()} د.ع',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: AppColors.primary,
                            ),
                          ),
                          if (entry.originalPrice > item.price) ...[
                            const SizedBox(width: 8),
                            Text(
                              '${entry.originalPrice.toLocaleString()} د.ع',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                color: AppColors.textSecondary,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (store.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.storefront_rounded,
                              size: 15,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                store,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (entry.expiryLabel != null) ...[
                        const SizedBox(height: 8),
                        CustomPaint(
                          painter: _DottedLinePainter(
                            color: const Color(0xFFD5DEE2),
                          ),
                          child: const SizedBox(
                            width: double.infinity,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.access_time_rounded,
                              size: 15,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                entry.expiryLabel!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 92,
                    height: 92,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AppImage(
                          imageData: item.image,
                          width: 92,
                          height: 92,
                          fit: BoxFit.cover,
                        ),
                        if (entry.discountPercent > 0)
                          Positioned(
                            top: 0,
                            left: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: const BoxDecoration(
                                color: AppColors.accent,
                                borderRadius: BorderRadius.only(
                                  bottomRight: Radius.circular(12),
                                ),
                              ),
                              child: Text(
                                '-${entry.discountPercent}%',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w900,
                                  fontSize: 11,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DottedLinePainter extends CustomPainter {
  _DottedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    const dash = 3.0;
    const gap = 3.0;
    var x = 0.0;
    final y = size.height / 2;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + dash, size.width), y),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DottedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}
