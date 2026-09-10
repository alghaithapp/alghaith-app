import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/extensions.dart';
import '../../../widgets/app_image.dart';
import '../real_estate_publish_flow.dart';
import 'real_estate_form_screen.dart';

enum _ReFilter { all, pending, approved, rejected }

/// إعلانات العقارات للزبون (يشمل الإعلانات القديمة للتجار بنفس رقم الهاتف).
class MyCustomerRealEstateScreen extends StatefulWidget {
  const MyCustomerRealEstateScreen({super.key});

  @override
  State<MyCustomerRealEstateScreen> createState() =>
      _MyCustomerRealEstateScreenState();
}

class _MyCustomerRealEstateScreenState extends State<MyCustomerRealEstateScreen> {
  static const int _pageSize = 10;
  static const Color _muted = Color(0xFF6B7C80);
  static const Color _line = Color(0xFFE4EAEC);
  static const Color _warn = Color(0xFFB7791F);

  final ScrollController _scrollController = ScrollController();
  final List<Map<String, dynamic>> _rows = [];
  _ReFilter _filter = _ReFilter.all;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore || _loading) return;
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
      _rows.clear();
      _hasMore = true;
    });
    try {
      final page = await SupabaseService.loadMyCustomerRealEstateListingsPage(
        limit: _pageSize,
        offset: 0,
      );
      if (!mounted) return;
      setState(() {
        _rows.addAll(page.items);
        _hasMore = page.hasMore;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر التحميل';
      });
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await SupabaseService.loadMyCustomerRealEstateListingsPage(
        limit: _pageSize,
        offset: _rows.length,
      );
      if (!mounted) return;
      setState(() {
        _rows.addAll(page.items);
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _openPublishChooser() async {
    await RealEstatePublishFlow.open(context);
    if (mounted) _reload();
  }

  Future<void> _openEdit(Map<String, dynamic> row) async {
    final item = ListItem.fromMap(row);
    final mode =
        (row['listing_mode'] ?? row['listingMode'] ?? 'sell').toString() ==
                'rent'
            ? 'rent'
            : 'sell';
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RealEstateFormScreen(mode: mode, item: item),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final id = (row['id'] ?? '').toString().trim();
    if (id.isEmpty) return;
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('حذف الإعلان؟', style: TextStyle(fontFamily: 'Cairo')),
        content: const Text(
          'سيتم حذف الإعلان نهائياً.',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await SupabaseService.deleteCustomerRealEstateListing(id);
    if (mounted) _reload();
  }

  _ReFilter _rowFilter(Map<String, dynamic> row) {
    final status =
        (row['approval_status'] ?? row['approvalStatus'] ?? '').toString().trim();
    final approved = row['is_approved'] == true || row['isApproved'] == true;
    if (approved || status == 'approved') return _ReFilter.approved;
    if (status == 'rejected') return _ReFilter.rejected;
    return _ReFilter.pending;
  }

  String _statusLabel(Map<String, dynamic> row) {
    switch (_rowFilter(row)) {
      case _ReFilter.approved:
        return 'معتمد';
      case _ReFilter.rejected:
        return 'مرفوض';
      case _ReFilter.pending:
      case _ReFilter.all:
        return 'بانتظار الموافقة';
    }
  }

  int _count(_ReFilter filter) {
    if (filter == _ReFilter.all) return _rows.length;
    return _rows.where((row) => _rowFilter(row) == filter).length;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _rows
        .where(
          (row) => _filter == _ReFilter.all || _rowFilter(row) == _filter,
        )
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF2F5F6),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'عقاراتي المنشورة',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            onPressed: _loading ? null : _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: _NewListingFab(onPressed: _openPublishChooser),
      body: Column(
        children: [
          if (!_loading && _error == null && _rows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: _SummaryBar(
                all: _count(_ReFilter.all),
                pending: _count(_ReFilter.pending),
                approved: _count(_ReFilter.approved),
              ),
            ),
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              children: [
                for (final entry in const [
                  (_ReFilter.all, 'الكل'),
                  (_ReFilter.pending, 'معلّق'),
                  (_ReFilter.approved, 'معتمد'),
                  (_ReFilter.rejected, 'مرفوض'),
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: _FilterChip(
                      label: entry.$2,
                      selected: _filter == entry.$1,
                      onTap: () => setState(() => _filter = entry.$1),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CupertinoActivityIndicator())
                : _error != null
                    ? Center(
                        child: TextButton(
                          onPressed: _reload,
                          child: Text(
                            '$_error — إعادة',
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      )
                    : visible.isEmpty
                        ? const _EmptyState()
                        : RefreshIndicator(
                            onRefresh: _reload,
                            color: AppColors.primary,
                            child: ListView.separated(
                              controller: _scrollController,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding:
                                  const EdgeInsets.fromLTRB(14, 4, 14, 110),
                              itemCount:
                                  visible.length + (_loadingMore ? 1 : 0),
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                if (index >= visible.length) {
                                  return const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Center(
                                      child: CupertinoActivityIndicator(),
                                    ),
                                  );
                                }
                                final row = visible[index];
                                return _ListingCard(
                                  row: row,
                                  status: _rowFilter(row),
                                  statusLabel: _statusLabel(row),
                                  onTap: () => _openEdit(row),
                                  onDelete: () => _delete(row),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _SummaryBar extends StatelessWidget {
  final int all;
  final int pending;
  final int approved;

  const _SummaryBar({
    required this.all,
    required this.pending,
    required this.approved,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xF268C828), Color(0xFF7AD63A)],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          _SummaryItem(value: '$all', label: 'الكل'),
          _SummaryItem(value: '$pending', label: 'معلّق'),
          _SummaryItem(value: '$approved', label: 'معتمد'),
        ],
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  final String value;
  final String label;

  const _SummaryItem({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? Colors.transparent : _MyCustomerRealEstateScreenState._line,
              width: 1.5,
            ),
            color: selected ? null : Colors.white,
            gradient: selected
                ? const LinearGradient(
                    colors: [AppColors.accentDark, AppColors.accent],
                  )
                : null,
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: selected
                  ? const Color(0xFF1A1200)
                  : _MyCustomerRealEstateScreenState._muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final _ReFilter status;
  final String statusLabel;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _ListingCard({
    required this.row,
    required this.status,
    required this.statusLabel,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final name = (row['name_ar'] ?? row['nameAr'] ?? 'عقار').toString();
    final price = (row['price'] as num?)?.toInt() ?? 0;
    final mode =
        (row['listing_mode'] ?? row['listingMode'] ?? 'sell').toString();
    final isRent = mode == 'rent';
    final image = (row['image'] ??
            row['image_url'] ??
            row['imageUrl'] ??
            row['image_base64'] ??
            '')
        .toString();
    final rejection =
        (row['rejection_message_ar'] ?? '').toString().trim();

    final statusColor = switch (status) {
      _ReFilter.approved => AppColors.success,
      _ReFilter.rejected => AppColors.error,
      _ReFilter.pending || _ReFilter.all =>
        _MyCustomerRealEstateScreenState._warn,
    };

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.04),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 86,
                    height: 86,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                isRent
                                    ? AppColors.accentDark
                                    : const Color(0xFF7AD63A),
                                AppColors.primaryDark,
                              ],
                            ),
                          ),
                        ),
                        if (image.trim().isNotEmpty)
                          AppImage(
                            imageData: image,
                            width: 86,
                            height: 86,
                            fit: BoxFit.cover,
                          ),
                        if (image.trim().isEmpty)
                          Center(
                            child: Text(
                              isRent ? 'إيجار' : 'بيع',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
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
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isRent ? 'إيجار' : 'بيع',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '${price.toLocaleString()} د.ع',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: statusColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              statusLabel,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                color: statusColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (rejection.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          rejection,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.error,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  children: [
                    Material(
                      color: AppColors.error.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: onDelete,
                        borderRadius: BorderRadius.circular(12),
                        child: const SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.error,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'تعديل',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _MyCustomerRealEstateScreenState._muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NewListingFab extends StatelessWidget {
  final VoidCallback onPressed;

  const _NewListingFab({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [Color(0xFFD00C00), AppColors.accent],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.38),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'إعلان جديد',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.home_work_outlined,
              size: 52,
              color: Color(0x4D68C828),
            ),
            SizedBox(height: 12),
            Text(
              'لا توجد إعلانات بعد',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: AppColors.primaryDark,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'انشر عقارك من زر «إعلان جديد» في الأسفل.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13.5,
                height: 1.6,
                fontWeight: FontWeight.w700,
                color: _MyCustomerRealEstateScreenState._muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
