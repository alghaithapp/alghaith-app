import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/catalog_contact_buttons.dart';
import '../services/customer_service.dart';
import 'customer_car_request_form_screen.dart';
import 'my_customer_car_requests_screen.dart';
import 'product_details_screen.dart';

/// شاشة كتالوج طلب مركبة/آلية حسب الهب (أجرة / حمل / معدات).
class CustomerCarRequestScreen extends StatefulWidget {
  final String hubId;

  const CustomerCarRequestScreen({
    super.key,
    this.hubId = 'car_request',
  });

  @override
  State<CustomerCarRequestScreen> createState() =>
      _CustomerCarRequestScreenState();
}

class _CustomerCarRequestScreenState extends State<CustomerCarRequestScreen> {
  static const _scaffold = Color(0xFFF2F2F7);
  static const _muted = Color(0xFF6B7C80);
  static const _line = Color(0xFFE4EAEC);
  static const _accentDark = Color(0xFFD00C00);

  late Future<List<ListItem>> _future;
  final _searchController = TextEditingController();
  String _query = '';

  String get _hubId =>
      MarketplaceCatalog.isCarRequestHub(widget.hubId)
          ? widget.hubId.trim()
          : 'car_request';

  String get _hubTitle => MarketplaceCatalog.titleForCarRequestHub(_hubId);

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<ListItem>> _load() async {
    final rows = await SupabaseService.loadCatalog(
      category: 'cars',
      subCategoryId: _hubId,
    );
    if (!mounted) return const [];
    final customer = context.read<CustomerService>();
    return rows.map(customer.catalogItemFromRow).toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _openPublish() async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لنشر خدمة $_hubTitle.',
    )) {
      return;
    }
    HapticFeedback.lightImpact();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CustomerCarRequestFormScreen(hubId: _hubId),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _openMyRequests() async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لعرض خدماتك.',
    )) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MyCustomerCarRequestsScreen(hubId: _hubId),
      ),
    );
    if (mounted) _reload();
  }

  List<ListItem> _filter(List<ListItem> items) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return items;
    return items
        .where(
          (item) =>
              item.nameAr.toLowerCase().contains(q) ||
              item.nameEn.toLowerCase().contains(q) ||
              item.categoryLabelAr.toLowerCase().contains(q) ||
              (item.address ?? '').toLowerCase().contains(q) ||
              (item.carColor ?? '').toLowerCase().contains(q) ||
              '${item.carYear ?? ''}'.contains(q),
        )
        .toList();
  }

  Color? _colorSwatch(String? name) {
    final key = (name ?? '').trim().toLowerCase();
    if (key.isEmpty) return null;
    const map = <String, Color>{
      'أبيض': Color(0xFFF5F5F5),
      'ابيض': Color(0xFFF5F5F5),
      'أسود': Color(0xFF1A1A1A),
      'اسود': Color(0xFF1A1A1A),
      'فضي': Color(0xFFB0B7BE),
      'رمادي': Color(0xFF8A9199),
      'أحمر': Color(0xFFC62828),
      'احمر': Color(0xFFC62828),
      'أزرق': Color(0xFF1565C0),
      'ازرق': Color(0xFF1565C0),
      'أخضر': Color(0xFF2E7D32),
      'اخضر': Color(0xFF2E7D32),
      'ذهبي': Color(0xFFC9A227),
      'بني': Color(0xFF6D4C41),
      'بيج': Color(0xFFD7CCC8),
    };
    for (final entry in map.entries) {
      if (key.contains(entry.key)) return entry.value;
    }
    return const Color(0xFF9AA8AC);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _scaffold,
        body: Column(
          children: [
            _buildNav(context),
            Expanded(
              child: Consumer<CustomerService>(
                builder: (context, customer, _) {
                  return FutureBuilder<List<ListItem>>(
                    future: _future,
                    builder: (context, snapshot) {
                      final loading =
                          snapshot.connectionState == ConnectionState.waiting;
                      final error = snapshot.hasError;
                      final items = _filter(snapshot.data ?? const []);

                      return CustomScrollView(
                        physics: const BouncingScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                children: [
                                  _buildPublishCta(),
                                  const SizedBox(height: 12),
                                  _buildSearch(),
                                  const SizedBox(height: 14),
                                ],
                              ),
                            ),
                          ),
                          if (loading)
                            const SliverFillRemaining(
                              hasScrollBody: false,
                              child:
                                  Center(child: CupertinoActivityIndicator()),
                            )
                          else if (error)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(
                                child: TextButton(
                                  onPressed: _reload,
                                  child: const Text(
                                    'تعذّر التحميل — أعد المحاولة',
                                    style: TextStyle(fontFamily: 'Cairo'),
                                  ),
                                ),
                              ),
                            )
                          else if (items.isEmpty)
                            const SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Text(
                                    'لا توجد خدمات حالياً.\nكن أول من ينشر.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      height: 1.55,
                                      color: _muted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            SliverPadding(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 0, 14, 28),
                              sliver: SliverList.separated(
                                itemCount: items.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final item = items[index];
                                  return _CarRequestCard(
                                    item: item,
                                    isFavorite: customer.isFavoriteId(item.id),
                                    colorSwatch: _colorSwatch(item.carColor),
                                    onOpen: () {
                                      Navigator.of(context).push(
                                        CupertinoPageRoute(
                                          builder: (_) => ProductDetailsScreen(
                                            item: item,
                                            footer: CatalogContactButtons(
                                              item: item,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                    onToggleFavorite: () {
                                      HapticFeedback.selectionClick();
                                      customer.toggleFavoriteItem(item);
                                    },
                                  );
                                },
                              ),
                            ),
                        ],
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
          _NavIconButton(
            icon: Icons.arrow_forward_ios_rounded,
            onTap: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Text(
              _hubTitle,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 16,
                color: Colors.white,
              ),
            ),
          ),
          _NavIconButton(
            icon: Icons.folder_outlined,
            onTap: _openMyRequests,
            tooltip: 'خدماتي',
          ),
        ],
      ),
    );
  }

  Widget _buildPublishCta() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openPublish,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [AppColors.accent, _accentDark],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.32),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.add_rounded, color: Colors.white, size: 22),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'انشر خدمة $_hubTitle',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearch() {
    return TextField(
      controller: _searchController,
      onChanged: (v) => setState(() => _query = v),
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        hintText: 'ابحث بالنوع، اللون، أو المدينة…',
        hintStyle: const TextStyle(
          fontFamily: 'Cairo',
          color: Color(0xFF9AA8AC),
          fontWeight: FontWeight.w600,
        ),
        filled: true,
        fillColor: Colors.white,
        prefixIcon: const Icon(
          CupertinoIcons.search,
          size: 18,
          color: _muted,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _line, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
    );
  }
}

class _NavIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  const _NavIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      ),
    );
    if (tooltip == null) return btn;
    return Tooltip(message: tooltip!, child: btn);
  }
}

class _CarRequestCard extends StatelessWidget {
  final ListItem item;
  final bool isFavorite;
  final Color? colorSwatch;
  final VoidCallback onOpen;
  final VoidCallback onToggleFavorite;

  const _CarRequestCard({
    required this.item,
    required this.isFavorite,
    required this.colorSwatch,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final year = item.carYear;
    final color = (item.carColor ?? '').trim();
    final typeLabel = item.categoryLabelAr.trim();
    final location = (item.address ?? '').trim();
    final showPrice = item.price > 0;
    final imageRef = (item.imageBase64?.trim().isNotEmpty == true)
        ? item.imageBase64
        : item.image;

    return Material(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE4EAEC)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 168,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: const Color(0xFF1C2224),
                    child: AppImage(
                      imageData: imageRef,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Color(0x590F1416),
                        ],
                        stops: [0.55, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Material(
                      color: isFavorite
                          ? Colors.white.withValues(alpha: 0.92)
                          : Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: onToggleFavorite,
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(
                            isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 18,
                            color: isFavorite
                                ? const Color(0xFFEF4444)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          item.nameAr,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            height: 1.35,
                          ),
                        ),
                      ),
                      if (showPrice) ...[
                        const SizedBox(width: 10),
                        Text(
                          '${item.price.toPrice()} \$',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (typeLabel.isNotEmpty ||
                      year != null ||
                      color.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (typeLabel.isNotEmpty)
                          _MetaChip(label: typeLabel, emphasized: true),
                        if (year != null)
                          _MetaChip(label: 'موديل $year'),
                        if (color.isNotEmpty)
                          _MetaChip(label: color, swatch: colorSwatch),
                      ],
                    ),
                  ],
                  if (location.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: Color(0xFF6B7C80),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            location,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF6B7C80),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final String label;
  final bool emphasized;
  final Color? swatch;

  const _MetaChip({
    required this.label,
    this.emphasized = false,
    this.swatch,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: emphasized
            ? AppColors.primary.withValues(alpha: 0.08)
            : const Color(0xFFF7F9FA),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: emphasized
              ? AppColors.primary.withValues(alpha: 0.14)
              : const Color(0xFFE4EAEC),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (swatch != null) ...[
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: swatch,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black12, width: 1.5),
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w700,
              color: emphasized
                  ? const Color(0xFF4FA01A)
                  : const Color(0xFF6B7C80),
            ),
          ),
        ],
      ),
    );
  }
}
