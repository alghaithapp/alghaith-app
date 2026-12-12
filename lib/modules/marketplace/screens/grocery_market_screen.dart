import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../../widgets/app_image.dart';
import '../providers/customer_checkout_context.dart';
import '../services/customer_checkout_service.dart';
import '../services/customer_service.dart';
import 'cart_screen.dart';
import 'product_details_screen.dart';

/// قسم من هايبر ماركت الغيث (الغذائية أو المنزلية): فئات وعروض ومخزون حي من الكاشير.
class GroceryMarketScreen extends StatefulWidget {
  final MarketplaceSubCategory subCategory;

  const GroceryMarketScreen({super.key, required this.subCategory});

  @override
  State<GroceryMarketScreen> createState() => _GroceryMarketScreenState();
}

const _font = 'Cairo';
const _pagePad = 12.0;
const _gridGap = 10.0;
const _cardTextExtent = 86.0;
const _sectionTitleExtent = 48.0;
const _sectionBottomPad = 8.0;
const _chipsExtent = 54.0;
const _offersExtent = 252.0;
const _offersKey = '_offers';
const _otherKey = '_other';

class _MarketData {
  final Map<String, dynamic> profile;
  final List<({String id, String nameAr})> sections;
  final List<Map<String, dynamic>> products;
  final String name;
  final String logo;
  final bool isOpen;
  final ({int min, int max})? delivery;

  const _MarketData({
    required this.profile,
    required this.sections,
    required this.products,
    required this.name,
    required this.logo,
    required this.isOpen,
    required this.delivery,
  });

  static _MarketData? parse(Map<String, dynamic>? raw) {
    if (raw == null || raw['profile'] is! Map) return null;
    final front = raw['storefront'] is Map
        ? Map<String, dynamic>.from(raw['storefront'] as Map)
        : <String, dynamic>{};
    final delivery = front['delivery'] is Map ? front['delivery'] as Map : null;
    final min = (delivery?['min'] as num?)?.toInt();
    final max = (delivery?['max'] as num?)?.toInt();
    return _MarketData(
      profile: Map<String, dynamic>.from(raw['profile'] as Map),
      sections: [
        for (final s in (raw['sections'] as List? ?? const []).whereType<Map>())
          if ((s['id']?.toString() ?? '').isNotEmpty)
            (id: s['id'].toString(), nameAr: s['nameAr']?.toString() ?? ''),
      ],
      products: [
        for (final p in (raw['products'] as List? ?? const []).whereType<Map>())
          Map<String, dynamic>.from(p),
      ],
      name: front['name']?.toString().trim().isNotEmpty == true
          ? front['name'].toString().trim()
          : 'ماركت الغيث',
      logo: front['logo']?.toString() ?? '',
      isOpen: front['isOpen'] != false,
      delivery: min == null ? null : (min: min, max: max ?? min),
    );
  }
}

/// معلومات الواجهة لكل منتج (من الخادم).
class _Front {
  final int? listPrice;
  final int discountPercent;
  final int? stockLeft;
  final bool lowStock;
  final bool soldOut;

  const _Front({
    this.listPrice,
    this.discountPercent = 0,
    this.stockLeft,
    this.lowStock = false,
    this.soldOut = false,
  });

  factory _Front.of(Map<String, dynamic> item) {
    final raw = item['storefront'];
    if (raw is! Map) return const _Front();
    return _Front(
      listPrice: (raw['listPrice'] as num?)?.toInt(),
      discountPercent: (raw['discountPercent'] as num?)?.toInt() ?? 0,
      stockLeft: (raw['stockLeft'] as num?)?.toInt(),
      lowStock: raw['lowStock'] == true,
      soldOut: raw['soldOut'] == true,
    );
  }

  bool get hasOffer => discountPercent > 0 && listPrice != null && !soldOut;
}

class _Group {
  final String id;
  final String title;
  final List<Map<String, dynamic>> items;

  const _Group(this.id, this.title, this.items);
}

class _GroceryMarketScreenState extends State<GroceryMarketScreen> {
  late Future<_MarketData?> _future = _load();
  final ScrollController _scroll = ScrollController();
  final TextEditingController _search = TextEditingController();
  final GlobalKey _sectionsStartKey = GlobalKey();
  final Map<String, String> _cartIds = {};

  String _query = '';
  String? _activeChip;
  double? _sectionsStart;
  List<_Group> _groups = const [];
  List<double> _groupOffsets = const [];
  bool _hasOffers = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncActiveChip);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<_MarketData?> _load() async {
    final data = _MarketData.parse(
      await SupabaseService.loadGroceryMarket(department: widget.subCategory.id),
    );
    _cartIds.clear();
    _sectionsStart = null;
    return data;
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next;
  }

  // ── السلة ──

  String _cartId(Map<String, dynamic> item, Map<String, dynamic> profile) {
    final key = item['id']?.toString() ?? '';
    return _cartIds.putIfAbsent(
      key,
      () => context.read<CustomerService>().listItemFromStoreProduct(item, profile).id,
    );
  }

  bool _requireAccount() => GuestGate.requireAccount(
        context,
        message: 'سجّل دخولك لإضافة المنتجات إلى السلة والتسوق.',
      );

  void _showBlocked(CustomerCheckoutService checkout) {
    final reason = checkout.lastCartBlockReason?.trim();
    showCupertinoDialog(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        content: Text(
          (reason != null && reason.isNotEmpty)
              ? reason
              : 'السلة تحتوي منتجات لا يمكن دمجها مع هذا الطلب. أكمل طلبك الحالي أو افرغ السلة أولاً.',
          style: const TextStyle(fontFamily: _font),
        ),
        actions: [
          CupertinoDialogAction(
            child: const Text('حسنًا', style: TextStyle(fontFamily: _font)),
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
      ),
    );
  }

  void _showLimit(int left) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          content: Text(
            'المتوفر $left فقط',
            style: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700),
          ),
        ),
      );
  }

  void _add(Map<String, dynamic> item, Map<String, dynamic> profile) {
    if (!_requireAccount()) return;
    final checkout = context.checkoutProvider;
    if (!checkout.addStoreProductToCart(item, profile)) _showBlocked(checkout);
  }

  void _increment(Map<String, dynamic> item, Map<String, dynamic> profile, int inCart) {
    final left = _Front.of(item).stockLeft;
    if (left != null && inCart >= left) {
      _showLimit(left);
      return;
    }
    final checkout = context.checkoutProvider;
    if (!checkout.incrementCartItem(_cartId(item, profile))) _showBlocked(checkout);
  }

  void _decrement(Map<String, dynamic> item, Map<String, dynamic> profile) {
    context.checkoutProvider.decrementCartItem(_cartId(item, profile));
  }

  void _openDetails(Map<String, dynamic> item, _MarketData data) {
    final product = context.read<CustomerService>().listItemFromStoreProduct(item, data.profile);
    final front = _Front.of(item);
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => ProductDetailsScreen(
          item: product,
          onPrimaryAction: front.soldOut || !data.isOpen ? null : (_) => _add(item, data.profile),
          primaryActionLabel: product.actionLabelAr,
        ),
      ),
    );
  }

  // ── الأقسام والتمرير ──

  List<_Group> _buildGroups(_MarketData data) {
    if (data.sections.isEmpty) {
      return [_Group(_otherKey, 'المنتجات', data.products)];
    }
    final known = {for (final s in data.sections) s.id};
    final groups = <_Group>[];
    for (final s in data.sections) {
      final items = data.products
          .where((p) => (p['section_id'] ?? p['sectionId'])?.toString() == s.id)
          .toList();
      if (items.isNotEmpty) groups.add(_Group(s.id, s.nameAr, items));
    }
    final other = data.products
        .where((p) => !known.contains((p['section_id'] ?? p['sectionId'])?.toString() ?? ''))
        .toList();
    if (other.isNotEmpty) {
      groups.add(_Group(_otherKey, groups.isEmpty ? 'المنتجات' : 'أخرى', other));
    }
    return groups;
  }

  ({int columns, double cardExtent}) _gridMetrics(double width) {
    final columns = math.max(2, math.min(5, (width / 200).floor()));
    final cardWidth = (width - _pagePad * 2 - _gridGap * (columns - 1)) / columns;
    return (columns: columns, cardExtent: cardWidth + _cardTextExtent);
  }

  double _groupExtent(int count, int columns, double cardExtent) {
    final rows = (count / columns).ceil();
    return _sectionTitleExtent + rows * cardExtent + math.max(0, rows - 1) * _gridGap + _sectionBottomPad;
  }

  void _measureSectionsStart() {
    final box = _sectionsStartKey.currentContext?.findRenderObject();
    final sliver = box?.parent;
    if (sliver is RenderSliver) {
      final start = sliver.constraints.precedingScrollExtent;
      if (_sectionsStart != start) {
        _sectionsStart = start;
        _syncActiveChip();
      }
    }
  }

  void _syncActiveChip() {
    final start = _sectionsStart;
    if (start == null || !_scroll.hasClients || _groups.isEmpty) return;
    final at = _scroll.offset + _chipsExtent + 1;
    String? active = _hasOffers ? _offersKey : _groups.first.id;
    if (at >= start) {
      active = _groups.first.id;
      for (var i = 0; i < _groups.length; i++) {
        if (at >= start + _groupOffsets[i]) active = _groups[i].id;
      }
    }
    if (active != _activeChip) setState(() => _activeChip = active);
  }

  void _scrollToChip(String id) {
    final start = _sectionsStart;
    if (start == null || !_scroll.hasClients) return;
    double target;
    if (id == _offersKey) {
      target = start - _offersExtent - _chipsExtent;
    } else {
      final i = _groups.indexWhere((g) => g.id == id);
      if (i < 0) return;
      target = start + _groupOffsets[i] - _chipsExtent;
    }
    target = target.clamp(0.0, _scroll.position.maxScrollExtent);
    setState(() => _activeChip = id);
    _scroll.animateTo(target, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  // ── البناء ──

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_MarketData?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _frame(const Center(child: CupertinoActivityIndicator(radius: 16)));
        }
        if (snapshot.hasError) {
          return _frame(_message('تعذر تحميل المنتجات.', retry: true));
        }
        final data = snapshot.data;
        if (data == null || data.products.isEmpty) {
          return _frame(_message('لا توجد منتجات حالياً.'));
        }
        return _storefront(data);
      },
    );
  }

  Widget _storefront(_MarketData data) {
    final width = MediaQuery.sizeOf(context).width;
    final metrics = _gridMetrics(width);
    final query = _query.trim();
    final searching = query.isNotEmpty;
    final offers = data.products.where((p) => _Front.of(p).hasOffer).toList()
      ..sort((a, b) => _Front.of(b).discountPercent.compareTo(_Front.of(a).discountPercent));

    _groups = _buildGroups(data);
    _hasOffers = offers.isNotEmpty;
    final offsets = <double>[];
    var acc = 0.0;
    for (final g in _groups) {
      offsets.add(acc);
      acc += _groupExtent(g.items.length, metrics.columns, metrics.cardExtent);
    }
    _groupOffsets = offsets;
    final chips = <({String id, String label})>[
      if (_hasOffers) (id: _offersKey, label: 'العروض'),
      for (final g in _groups) (id: g.id, label: g.title),
    ];
    final showChips = !searching && chips.length > 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measureSectionsStart();
    });

    final results = searching
        ? data.products.where((p) => (p['name_ar'] ?? p['nameAr'] ?? '').toString().contains(query)).toList()
        : const <Map<String, dynamic>>[];

    Widget grid(List<Map<String, dynamic>> items) => SliverPadding(
          padding: const EdgeInsets.fromLTRB(_pagePad, 0, _pagePad, _sectionBottomPad),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: metrics.columns,
              mainAxisSpacing: _gridGap,
              crossAxisSpacing: _gridGap,
              mainAxisExtent: metrics.cardExtent,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => _ProductCard(
                item: items[i],
                canOrder: data.isOpen,
                cartId: () => _cartId(items[i], data.profile),
                onOpen: () => _openDetails(items[i], data),
                onAdd: () => _add(items[i], data.profile),
                onIncrement: (inCart) => _increment(items[i], data.profile, inCart),
                onDecrement: () => _decrement(items[i], data.profile),
              ),
              childCount: items.length,
            ),
          ),
        );

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: _appBar(widget.subCategory.titleAr),
      body: Stack(
        children: [
          RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _refresh,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _MarketHeader(data: data)),
                SliverToBoxAdapter(child: _searchField()),
                if (showChips)
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _ChipsDelegate(
                      chips: chips,
                      active: _activeChip ?? chips.first.id,
                      onTap: _scrollToChip,
                    ),
                  ),
                if (searching) ...[
                  if (results.isEmpty)
                    SliverToBoxAdapter(child: _message('لا نتائج.'))
                  else ...[
                    const SliverToBoxAdapter(child: SizedBox(height: 4)),
                    grid(results),
                  ],
                ] else ...[
                  if (_hasOffers)
                    SliverToBoxAdapter(
                      child: _OffersStrip(
                        items: offers,
                        canOrder: data.isOpen,
                        cartId: (item) => _cartId(item, data.profile),
                        onOpen: (item) => _openDetails(item, data),
                        onAdd: (item) => _add(item, data.profile),
                        onIncrement: (item, inCart) => _increment(item, data.profile, inCart),
                        onDecrement: (item) => _decrement(item, data.profile),
                      ),
                    ),
                  SliverToBoxAdapter(child: SizedBox(key: _sectionsStartKey, height: 0)),
                  for (final g in _groups) ...[
                    SliverToBoxAdapter(child: _SectionTitle(title: g.title, count: g.items.length)),
                    grid(g.items),
                  ],
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 110)),
              ],
            ),
          ),
          const PositionedDirectional(
            start: 12,
            end: 12,
            bottom: 14,
            child: SafeArea(top: false, child: _CartBar()),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _appBar(String title) {
    return AppBar(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      title: Text(
        title,
        style: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w800, fontSize: 17),
      ),
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(_pagePad, 10, _pagePad, 6),
      child: CupertinoSearchTextField(
        controller: _search,
        placeholder: 'ابحث عن منتج',
        style: const TextStyle(fontFamily: _font, fontSize: 15),
        placeholderStyle: const TextStyle(fontFamily: _font, fontSize: 15, color: AppColors.textSecondary),
        backgroundColor: Colors.white,
        onChanged: (v) => setState(() => _query = v),
      ),
    );
  }

  Widget _frame(Widget child) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: _appBar(widget.subCategory.titleAr),
      body: child,
    );
  }

  Widget _message(String text, {bool retry = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, style: const TextStyle(fontFamily: _font, fontSize: 16)),
            if (retry) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => setState(() => _future = _load()),
                child: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(fontFamily: _font, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── رأس الماركت ──

class _MarketHeader extends StatelessWidget {
  final _MarketData data;

  const _MarketHeader({required this.data});

  @override
  Widget build(BuildContext context) {
    final initial = data.name.characters.isEmpty ? 'غ' : data.name.characters.first;
    final delivery = data.delivery;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withValues(alpha: 0.12),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.35), width: 1.5),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: data.logo.isNotEmpty
                ? AppImage(imageData: data.logo, width: 64, height: 64, fit: BoxFit.cover)
                : Text(
                    initial,
                    style: const TextStyle(
                      fontFamily: _font,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primaryDark,
                    ),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: _font,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _InfoPill(
                      icon: Icons.circle,
                      iconSize: 9,
                      label: data.isOpen ? 'مفتوح الآن' : 'مغلق الآن',
                      color: data.isOpen ? AppColors.success : AppColors.error,
                    ),
                    if (delivery != null)
                      _InfoPill(
                        icon: CupertinoIcons.clock,
                        iconSize: 14,
                        label: delivery.min == delivery.max
                            ? 'التوصيل ${delivery.min} دقيقة'
                            : 'التوصيل ${delivery.min}–${delivery.max} دقيقة',
                        color: AppColors.textSecondary,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final IconData icon;
  final double iconSize;
  final String label;
  final Color color;

  const _InfoPill({required this.icon, required this.iconSize, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontFamily: _font, fontSize: 12.5, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

// ── شريط الأقسام الثابت ──

class _ChipsDelegate extends SliverPersistentHeaderDelegate {
  final List<({String id, String label})> chips;
  final String active;
  final ValueChanged<String> onTap;

  _ChipsDelegate({required this.chips, required this.active, required this.onTap});

  @override
  double get minExtent => _chipsExtent;

  @override
  double get maxExtent => _chipsExtent;

  @override
  bool shouldRebuild(_ChipsDelegate old) => old.active != active || old.chips != chips;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.scaffold,
        boxShadow: overlapsContent || shrinkOffset > 0
            ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))]
            : null,
      ),
      child: _ChipsRow(chips: chips, active: active, onTap: onTap),
    );
  }
}

class _ChipsRow extends StatefulWidget {
  final List<({String id, String label})> chips;
  final String active;
  final ValueChanged<String> onTap;

  const _ChipsRow({required this.chips, required this.active, required this.onTap});

  @override
  State<_ChipsRow> createState() => _ChipsRowState();
}

class _ChipsRowState extends State<_ChipsRow> {
  final Map<String, GlobalKey> _keys = {};
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _ChipsRow old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      // يبقي القسم النشط ظاهراً في الشريط (تمرير الشريط وحده، لا الصفحة).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = _keys[widget.active]?.currentContext?.findRenderObject();
        if (box == null || !_controller.hasClients) return;
        final target = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0.5).offset;
        _controller.animateTo(
          target.clamp(0.0, _controller.position.maxScrollExtent),
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: _pagePad, vertical: 9),
      itemCount: widget.chips.length,
      separatorBuilder: (_, __) => const SizedBox(width: 8),
      itemBuilder: (context, i) {
        final chip = widget.chips[i];
        final selected = chip.id == widget.active;
        final isOffers = chip.id == _offersKey;
        final tone = isOffers ? AppColors.accent : AppColors.primary;
        return GestureDetector(
          key: _keys.putIfAbsent(chip.id, GlobalKey.new),
          onTap: () => widget.onTap(chip.id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? tone : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: selected ? tone : const Color(0xFFE2E2E8)),
            ),
            child: Text(
              chip.label,
              style: TextStyle(
                fontFamily: _font,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : (isOffers ? AppColors.accent : AppColors.textPrimary),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final int count;

  const _SectionTitle({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _sectionTitleExtent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _pagePad + 2),
        child: Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                fontFamily: _font,
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$count',
              style: const TextStyle(fontFamily: _font, fontSize: 13, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

// ── العروض ──

class _OffersStrip extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final bool canOrder;
  final String Function(Map<String, dynamic>) cartId;
  final void Function(Map<String, dynamic>) onOpen;
  final void Function(Map<String, dynamic>) onAdd;
  final void Function(Map<String, dynamic>, int) onIncrement;
  final void Function(Map<String, dynamic>) onDecrement;

  const _OffersStrip({
    required this.items,
    required this.canOrder,
    required this.cartId,
    required this.onOpen,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _offersExtent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(
            height: 44,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: _pagePad + 2),
              child: Row(
                children: [
                  Icon(CupertinoIcons.flame_fill, color: AppColors.accent, size: 20),
                  SizedBox(width: 6),
                  Text(
                    'عروض اليوم',
                    style: TextStyle(
                      fontFamily: _font,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(_pagePad, 0, _pagePad, 8),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: _gridGap),
              itemBuilder: (context, i) {
                final item = items[i];
                return SizedBox(
                  width: 142,
                  child: _ProductCard(
                    item: item,
                    canOrder: canOrder,
                    compact: true,
                    cartId: () => cartId(item),
                    onOpen: () => onOpen(item),
                    onAdd: () => onAdd(item),
                    onIncrement: (inCart) => onIncrement(item, inCart),
                    onDecrement: () => onDecrement(item),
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

// ── بطاقة المنتج ──

class _ProductCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool canOrder;
  final bool compact;
  final String Function() cartId;
  final VoidCallback onOpen;
  final VoidCallback onAdd;
  final ValueChanged<int> onIncrement;
  final VoidCallback onDecrement;

  const _ProductCard({
    required this.item,
    required this.canOrder,
    required this.cartId,
    required this.onOpen,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final front = _Front.of(item);
    final id = cartId();
    final inCart = context.select<CustomerCheckoutService, int>((checkout) {
      for (final c in checkout.cart) {
        if (c.id == id) return c.count;
      }
      return 0;
    });
    final price = parseProductPrice(item);
    final name = (item['name_ar'] ?? item['nameAr'] ?? '').toString();
    final image = ImageStorageService.resolveDisplayImage(
      imageBase64: item['image_base64']?.toString(),
      image: item['image']?.toString(),
      imageUrl: item['image_url']?.toString(),
    );
    Widget picture = AppImage(imageData: image, fit: BoxFit.cover);
    if (front.soldOut) {
      picture = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.33, 0.33, 0.33, 0, 0, //
          0.33, 0.33, 0.33, 0, 0, //
          0.33, 0.33, 0.33, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
        child: picture,
      );
    }

    return GestureDetector(
      onTap: onOpen,
      child: Opacity(
        opacity: front.soldOut ? 0.6 : 1,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(color: const Color(0xFFF6F6F8), child: picture),
                    if (front.hasOffer)
                      PositionedDirectional(
                        top: 8,
                        start: 8,
                        child: _Badge(label: 'خصم ${front.discountPercent}٪', color: AppColors.accent),
                      ),
                    if (front.soldOut)
                      const Center(child: _Badge(label: 'نفد', color: Color(0xFF555555), large: true))
                    else if (front.lowStock && front.stockLeft != null)
                      PositionedDirectional(
                        top: 8,
                        end: 8,
                        child: _Badge(label: 'باقي ${front.stockLeft}', color: const Color(0xFFEF6C00)),
                      ),
                    if (!front.soldOut)
                      PositionedDirectional(
                        bottom: 8,
                        end: 8,
                        child: _QtyControl(
                          count: inCart,
                          enabled: canOrder,
                          canIncrease: front.stockLeft == null || inCart < front.stockLeft!,
                          onAdd: onAdd,
                          onIncrement: () => onIncrement(inCart),
                          onDecrement: onDecrement,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: _font,
                          fontSize: compact ? 12.5 : 13.5,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Text(
                            '${price.toPrice()} د.ع',
                            style: TextStyle(
                              fontFamily: _font,
                              fontSize: compact ? 13 : 14,
                              fontWeight: FontWeight.w900,
                              color: front.hasOffer ? AppColors.accent : AppColors.primaryDark,
                            ),
                          ),
                          if (front.hasOffer)
                            Text(
                              front.listPrice!.toPrice(),
                              style: const TextStyle(
                                fontFamily: _font,
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final bool large;

  const _Badge({required this.label, required this.color, this.large = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 14 : 7, vertical: large ? 5 : 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: _font,
          fontSize: large ? 14 : 11,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// زر + يتحول إلى (− العدد +) بعد الإضافة.
class _QtyControl extends StatelessWidget {
  final int count;
  final bool enabled;
  final bool canIncrease;
  final VoidCallback onAdd;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const _QtyControl({
    required this.count,
    required this.enabled,
    required this.canIncrease,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  Widget build(BuildContext context) {
    final color = enabled ? AppColors.primary : const Color(0xFFB8B8BE);
    Widget button(IconData icon, VoidCallback? onTap, {Color? tint}) => SizedBox(
          width: 34,
          height: 34,
          child: IconButton(
            padding: EdgeInsets.zero,
            onPressed: onTap,
            icon: Icon(icon, size: 18, color: tint ?? Colors.white),
          ),
        );

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: Container(
        height: 34,
        decoration: BoxDecoration(
          color: count > 0 ? Colors.white : color,
          borderRadius: BorderRadius.circular(17),
          border: count > 0 ? Border.all(color: color, width: 1.5) : null,
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: count == 0
            ? button(Icons.add_rounded, enabled ? onAdd : null)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  button(Icons.add_rounded, enabled && canIncrease ? onIncrement : null,
                      tint: enabled && canIncrease ? color : const Color(0xFFC8C8CE)),
                  Text(
                    '$count',
                    style: TextStyle(fontFamily: _font, fontSize: 14, fontWeight: FontWeight.w900, color: color),
                  ),
                  button(count == 1 ? CupertinoIcons.delete : Icons.remove_rounded, onDecrement, tint: color),
                ],
              ),
      ),
    );
  }
}

// ── شريط السلة العائم ──

class _CartBar extends StatelessWidget {
  const _CartBar();

  @override
  Widget build(BuildContext context) {
    final count = context.select<CustomerCheckoutService, int>((c) => c.cartCount);
    final total = context.select<CustomerCheckoutService, int>((c) => c.cartTotal);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(begin: const Offset(0, 1.4), end: Offset.zero).animate(animation),
        child: child,
      ),
      child: count == 0
          ? const SizedBox.shrink()
          : Material(
              key: const ValueKey('cart-bar'),
              color: AppColors.primaryDark,
              elevation: 6,
              shadowColor: Colors.black38,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute(builder: (_) => const CartScreen()),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        constraints: const BoxConstraints(minWidth: 30),
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            fontFamily: _font,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'عرض السلة',
                          style: TextStyle(
                            fontFamily: _font,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      Text(
                        '${total.toPrice()} د.ع',
                        style: const TextStyle(
                          fontFamily: _font,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          fontSize: 16,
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
