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
import 'customer_offer_form_screen.dart';
import 'my_customer_offers_screen.dart';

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
        final endOnly = DateTime(endDate.year, endDate.month, endDate.day);
        daysLeft = endOnly.difference(todayOnly).inDays;
      }
      return _OfferItem(
        item: item.copyWith(price: discounted),
        originalPrice: original,
        discountPercent: discount,
        offerTitle: offerTitle,
        endDate: endRaw,
        createdAt: row['created_at']?.toString() ??
            row['createdAt']?.toString() ??
            '',
        daysLeft: daysLeft,
      );
    }).where((entry) {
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
        list = [...list]
          ..sort((a, b) => b.discountPercent.compareTo(a.discountPercent));
        break;
      case _OffersSortChip.newest:
        list = [...list]..sort((a, b) {
            final aAt = DateTime.tryParse(a.createdAt) ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final bAt = DateTime.tryParse(b.createdAt) ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final byCreated = bAt.compareTo(aAt);
            if (byCreated != 0) return byCreated;
            return b.item.id.compareTo(a.item.id);
          });
        break;
      case _OffersSortChip.all:
        break;
    }
    return list;
  }

  Future<void> _openPublish() async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لنشر عرض.',
    )) {
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CustomerOfferFormScreen()),
    );
    if (saved == true && mounted) _reload();
  }

  void _openMyOffers() {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإدارة عروضك.',
    )) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MyCustomerOffersScreen()),
    );
  }

  void _openOffer(_OfferItem entry) {
    Navigator.of(context).push(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final customer = context.watchCustomerProvider();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          _OffersAppBar(
            hideBack: widget.hideBack,
            onMyOffers: _openMyOffers,
          ),
          Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: _PublishStrip(onPressed: _openPublish),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن عرض أو متجر…',
                      hintStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        color: Color(0xFF6B7C80),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.primary,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFD7E0E3)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFD7E0E3)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.primary,
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
                _SortTabs(
                  chip: _chip,
                  onChanged: (value) => setState(() => _chip = value),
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
                        return _EmptyOffersState(
                          hasQuery: _query.trim().isNotEmpty,
                          onPublish: _openPublish,
                        );
                      }

                      return RefreshIndicator(
                        onRefresh: () async => _reload(),
                        color: AppColors.primary,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final entry = items[index];
                            return _DealCard(
                              entry: entry,
                              isFavorite: customer.isFavoriteId(entry.item.id),
                              onOpen: () => _openOffer(entry),
                              onToggleFavorite: () {
                                if (!GuestGate.requireAccount(
                                  context,
                                  message:
                                      'سجّل دخولك لإضافة العروض إلى المفضلة.',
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
          ),
        ],
      ),
    );
  }
}

class _OffersAppBar extends StatelessWidget {
  const _OffersAppBar({
    required this.hideBack,
    required this.onMyOffers,
  });

  final bool hideBack;
  final VoidCallback onMyOffers;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(8, top + 6, 8, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-0.2, -1),
          end: Alignment(0.4, 1),
          colors: [Color(0xFF1A6D7A), AppColors.primary],
        ),
      ),
      child: Row(
        children: [
          if (!hideBack)
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              style: IconButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            )
          else
            const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'العروض والخصومات',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 17,
                color: Colors.white,
              ),
            ),
          ),
          IconButton(
            tooltip: 'عروضي',
            onPressed: onMyOffers,
            style: IconButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            icon: const Icon(Icons.star_rounded, color: AppColors.accent),
          ),
        ],
      ),
    );
  }
}

class _PublishStrip extends StatelessWidget {
  const _PublishStrip({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: AppColors.accentGradientLinear,
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: Color(0x1F000000),
                child: Icon(Icons.add_rounded, size: 16, color: Color(0xFF1A1205)),
              ),
              SizedBox(width: 8),
              Text(
                'انشر منتجك',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: Color(0xFF1A1205),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SortTabs extends StatelessWidget {
  const _SortTabs({
    required this.chip,
    required this.onChanged,
  });

  final _OffersSortChip chip;
  final ValueChanged<_OffersSortChip> onChanged;

  static const _tabs = <(_OffersSortChip, String)>[
    (_OffersSortChip.all, 'الكل'),
    (_OffersSortChip.highestDiscount, 'أعلى خصم'),
    (_OffersSortChip.newest, 'الأحدث'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        border: const Border(
          bottom: BorderSide(color: Color(0xFFD7E0E3), width: 1.5),
        ),
      ),
      child: Row(
        children: [
          for (final (kind, label) in _tabs)
            Expanded(
              child: InkWell(
                onTap: () => onChanged(kind),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color:
                            chip == kind ? AppColors.accent : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: chip == kind
                          ? AppColors.primary
                          : const Color(0xFF6B7C80),
                    ),
                  ),
                ),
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
  final String createdAt;
  final int? daysLeft;

  const _OfferItem({
    required this.item,
    required this.originalPrice,
    required this.discountPercent,
    required this.offerTitle,
    required this.endDate,
    required this.createdAt,
    required this.daysLeft,
  });

  String get displayTitle =>
      offerTitle.trim().isNotEmpty ? offerTitle.trim() : item.nameAr;

  String? get expiryLabel {
    final left = daysLeft;
    if (left == null) return null;
    if (left <= 0) return 'ينتهي اليوم';
    if (left == 1) return 'متبقي يوم واحد';
    if (left == 2) return 'متبقي يومان';
    if (left <= 10) return 'متبقي $left أيام';
    return 'متبقي $left يوم';
  }
}

class _DealCard extends StatelessWidget {
  const _DealCard({
    required this.entry,
    required this.isFavorite,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  final _OfferItem entry;
  final bool isFavorite;
  final VoidCallback onOpen;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final item = entry.item;
    final store = (item.merchantStoreName ?? '').trim();
    const radius = BorderRadius.only(
      topRight: Radius.circular(16),
      bottomRight: Radius.circular(16),
      topLeft: Radius.circular(6),
      bottomLeft: Radius.circular(6),
    );

    return Material(
      color: Colors.white,
      elevation: 0,
      borderRadius: radius,
      child: InkWell(
        onTap: onOpen,
        borderRadius: radius,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: const Color(0xFFD7E0E3)),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 108,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(15),
                        ),
                        child: ColoredBox(
                          color: const Color(0xFFD7E6E9),
                          child: AppImage(
                            imageData: item.image,
                            width: 108,
                            height: 108,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 18,
                        bottom: 18,
                        child: Container(
                          width: 3,
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.9),
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(2),
                            ),
                          ),
                        ),
                      ),
                      if (entry.discountPercent > 0)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              gradient: AppColors.accentGradientLinear,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      AppColors.accent.withValues(alpha: 0.35),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${entry.discountPercent}%',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                    color: Color(0xFF1A1205),
                                    height: 1.1,
                                  ),
                                ),
                                const Text(
                                  'خصم',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w800,
                                    fontSize: 9,
                                    color: Color(0xFF1A1205),
                                    height: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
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
                                  fontSize: 14.5,
                                  height: 1.25,
                                  color: AppColors.primary,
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
                                    size: 20,
                                    color: isFavorite
                                        ? const Color(0xFFE53935)
                                        : AppColors.accent,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (store.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            store,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                              color: Color(0xFF6B7C80),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: item.price.toLocaleString(),
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                      color: AppColors.primary,
                                      height: 1.15,
                                    ),
                                  ),
                                  const TextSpan(
                                    text: ' د.ع',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                      color: Color(0xFF6B7C80),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (entry.originalPrice > item.price) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${entry.originalPrice.toLocaleString()} د.ع',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  color: Color(0xFF6B7C80),
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (entry.expiryLabel != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 13,
                                  color: AppColors.accentDark,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    entry.expiryLabel!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                      color: AppColors.accentDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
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

class _EmptyOffersState extends StatelessWidget {
  const _EmptyOffersState({
    required this.hasQuery,
    required this.onPublish,
  });

  final bool hasQuery;
  final VoidCallback onPublish;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.1),
                    AppColors.accent.withValues(alpha: 0.12),
                  ],
                ),
              ),
              child: const Icon(
                Icons.local_offer_outlined,
                size: 34,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              hasQuery ? 'لا توجد نتائج' : 'لا توجد عروض حالياً',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 16,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasQuery
                  ? 'جرّب تغيير البحث أو الفلتر.'
                  : 'جرّب تغيير البحث أو الفلتر، أو انشر منتجك ليظهر للزبائن.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Color(0xFF6B7C80),
                height: 1.5,
              ),
            ),
            if (!hasQuery) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onPublish,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: const Color(0xFF1A1205),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'انشر منتجك',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
