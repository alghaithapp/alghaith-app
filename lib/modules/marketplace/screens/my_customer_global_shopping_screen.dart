import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/extensions.dart';
import '../../../widgets/app_image.dart';
import 'customer_global_shopping_form_screen.dart';

enum _GlobalShoppingFilter { all, pending, approved, rejected }

/// قائمة إعلانات التسوق من الخارج للزبون — تصميم «رف السوق النظيف».
class MyCustomerGlobalShoppingScreen extends StatefulWidget {
  const MyCustomerGlobalShoppingScreen({super.key});

  @override
  State<MyCustomerGlobalShoppingScreen> createState() =>
      _MyCustomerGlobalShoppingScreenState();
}

class _MyCustomerGlobalShoppingScreenState
    extends State<MyCustomerGlobalShoppingScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  _GlobalShoppingFilter _filter = _GlobalShoppingFilter.all;

  @override
  void initState() {
    super.initState();
    _future = SupabaseService.loadMyCustomerGlobalShoppingListings();
  }

  void _reload() {
    setState(() {
      _future = SupabaseService.loadMyCustomerGlobalShoppingListings();
    });
  }

  Future<void> _openForm([Map<String, dynamic>? existing]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            CustomerGlobalShoppingFormScreen(existing: existing),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  _GlobalShoppingFilter _rowFilter(Map<String, dynamic> row) {
    final status =
        (row['approval_status'] ?? row['approvalStatus'] ?? '').toString().trim();
    final approved = row['is_approved'] == true || row['isApproved'] == true;
    if (approved || status == 'approved') return _GlobalShoppingFilter.approved;
    if (status == 'rejected') return _GlobalShoppingFilter.rejected;
    return _GlobalShoppingFilter.pending;
  }

  String _statusLabel(Map<String, dynamic> row) {
    final kind = _rowFilter(row);
    if (kind == _GlobalShoppingFilter.approved) {
      final days = row['days_left'];
      if (days is num && days >= 0) {
        return 'معتمد — متبقّي ${days.round()} يوم';
      }
      return 'معتمد (7 أيام)';
    }
    if (kind == _GlobalShoppingFilter.rejected) return 'مرفوض';
    return 'بانتظار الموافقة';
  }

  Color _statusFg(Map<String, dynamic> row) {
    switch (_rowFilter(row)) {
      case _GlobalShoppingFilter.approved:
        return const Color(0xFF2E7D32);
      case _GlobalShoppingFilter.rejected:
        return const Color(0xFFC62828);
      case _GlobalShoppingFilter.pending:
      case _GlobalShoppingFilter.all:
        return const Color(0xFFB57A00);
    }
  }

  Color _statusBg(Map<String, dynamic> row) {
    switch (_rowFilter(row)) {
      case _GlobalShoppingFilter.approved:
        return const Color(0xFF2E7D32).withValues(alpha: 0.12);
      case _GlobalShoppingFilter.rejected:
        return const Color(0xFFC62828).withValues(alpha: 0.10);
      case _GlobalShoppingFilter.pending:
      case _GlobalShoppingFilter.all:
        return const Color(0xFFF9A825).withValues(alpha: 0.16);
    }
  }

  Future<void> _delete(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الإعلان؟', style: TextStyle(fontFamily: 'Cairo')),
        content: const Text(
          'سيتم حذف الإعلان نهائياً.',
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
      await SupabaseService.deleteCustomerGlobalShoppingListing(id);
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

  List<Map<String, dynamic>> _filtered(List<Map<String, dynamic>> items) {
    if (_filter == _GlobalShoppingFilter.all) return items;
    return items.where((row) => _rowFilter(row) == _filter).toList();
  }

  int _count(List<Map<String, dynamic>> items, _GlobalShoppingFilter kind) {
    if (kind == _GlobalShoppingFilter.all) return items.length;
    return items.where((row) => _rowFilter(row) == kind).length;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: _NewListingFab(onPressed: () => _openForm()),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final items = snapshot.data ?? const <Map<String, dynamic>>[];
          final filtered = _filtered(items);
          final total = items.length;

          return Column(
            children: [
              _GlobalShoppingAppBar(
                countLabel: loading
                    ? '…'
                    : total == 0
                        ? 'لا إعلانات'
                        : total == 1
                            ? 'إعلان واحد'
                            : '$total إعلانات',
                onRefresh: loading ? null : _reload,
              ),
              if (snapshot.hasError)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'تعذّر تحميل إعلاناتك',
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
                  ),
                )
              else if (loading && items.isEmpty)
                const Expanded(
                  child: Center(child: CupertinoActivityIndicator()),
                )
              else ...[
                _StatusFilterBar(
                  filter: _filter,
                  counts: {
                    _GlobalShoppingFilter.all: _count(items, _GlobalShoppingFilter.all),
                    _GlobalShoppingFilter.pending:
                        _count(items, _GlobalShoppingFilter.pending),
                    _GlobalShoppingFilter.approved:
                        _count(items, _GlobalShoppingFilter.approved),
                    _GlobalShoppingFilter.rejected:
                        _count(items, _GlobalShoppingFilter.rejected),
                  },
                  onChanged: (value) => setState(() => _filter = value),
                ),
                Expanded(
                  child: items.isEmpty
                      ? _EmptyGlobalShoppingState(onAdd: () => _openForm())
                      : RefreshIndicator(
                          onRefresh: () async => _reload(),
                          color: AppColors.primary,
                          child: filtered.isEmpty
                              ? ListView(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    40,
                                    16,
                                    120,
                                  ),
                                  children: const [
                                    Text(
                                      'لا توجد إعلانات في هذا التصنيف.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        color: AppColors.textSecondary,
                                        height: 1.5,
                                      ),
                                    ),
                                  ],
                                )
                              : ListView.separated(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    10,
                                    12,
                                    108,
                                  ),
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 14),
                                  itemBuilder: (context, index) {
                                    final row = filtered[index];
                                    final id = row['id']?.toString() ?? '';
                                    final name =
                                        row['name_ar']?.toString() ?? '';
                                    final price =
                                        (row['price'] as num?)?.toInt() ?? 0;
                                    final image =
                                        row['image']?.toString() ??
                                            row['image_url']?.toString() ??
                                            '';
                                    final rejection = row['rejection_message_ar']
                                            ?.toString()
                                            .trim() ??
                                        '';
                                    return _ShelfListingCard(
                                      name: name,
                                      priceLabel:
                                          '${price.toLocaleString()} د.ع',
                                      image: image,
                                      statusLabel: _statusLabel(row),
                                      statusFg: _statusFg(row),
                                      statusBg: _statusBg(row),
                                      rejection: rejection,
                                      onOpen: () => _openForm(row),
                                      onDelete: id.isEmpty
                                          ? null
                                          : () => _delete(id),
                                    );
                                  },
                                ),
                        ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _GlobalShoppingAppBar extends StatelessWidget {
  const _GlobalShoppingAppBar({
    required this.countLabel,
    required this.onRefresh,
  });

  final String countLabel;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(8, top + 8, 8, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-0.2, -1),
          end: Alignment(0.4, 1),
          colors: [Color(0xFF1A6D7A), AppColors.primary],
        ),
      ),
      child: Row(
        children: [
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
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إعلاناتي — التسوق من الخارج',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    color: Colors.white,
                    height: 1.2,
                  ),
                ),
                Text(
                  countLabel,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onRefresh,
            tooltip: 'تحديث',
            style: IconButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterBar extends StatelessWidget {
  const _StatusFilterBar({
    required this.filter,
    required this.counts,
    required this.onChanged,
  });

  final _GlobalShoppingFilter filter;
  final Map<_GlobalShoppingFilter, int> counts;
  final ValueChanged<_GlobalShoppingFilter> onChanged;

  static const _tabs = <(_GlobalShoppingFilter, String)>[
    (_GlobalShoppingFilter.all, 'الكل'),
    (_GlobalShoppingFilter.pending, 'معلق'),
    (_GlobalShoppingFilter.approved, 'معتمد'),
    (_GlobalShoppingFilter.rejected, 'مرفوض'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 0),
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
                        color: filter == kind
                            ? AppColors.accent
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            color: filter == kind
                                ? AppColors.primary
                                : const Color(0xFF6B7C80),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${counts[kind] ?? 0}',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          color: filter == kind
                              ? AppColors.accentDark
                              : const Color(0xFF6B7C80).withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShelfListingCard extends StatelessWidget {
  const _ShelfListingCard({
    required this.name,
    required this.priceLabel,
    required this.image,
    required this.statusLabel,
    required this.statusFg,
    required this.statusBg,
    required this.rejection,
    required this.onOpen,
    required this.onDelete,
  });

  final String name;
  final String priceLabel;
  final String image;
  final String statusLabel;
  final Color statusFg;
  final Color statusBg;
  final String rejection;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: Colors.white,
          elevation: 0,
          shadowColor: Colors.transparent,
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(14),
            bottomRight: Radius.circular(14),
            topLeft: Radius.circular(4),
            bottomLeft: Radius.circular(4),
          ),
          child: InkWell(
            onTap: onOpen,
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(14),
              bottomRight: Radius.circular(14),
              topLeft: Radius.circular(4),
              bottomLeft: Radius.circular(4),
            ),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(14),
                  bottomRight: Radius.circular(14),
                  topLeft: Radius.circular(4),
                  bottomLeft: Radius.circular(4),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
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
                          ColoredBox(
                            color: const Color(0xFFD7E6E9),
                            child: AppImage(
                              imageData: image.isEmpty ? null : image,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: Container(
                                width: 3,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: AppColors.accent.withValues(alpha: 0.85),
                                  borderRadius: const BorderRadius.horizontal(
                                    left: Radius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 10, 9),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    name.isEmpty ? '—' : name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                                if (onDelete != null)
                                  IconButton(
                                    onPressed: onDelete,
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 28,
                                      minHeight: 28,
                                    ),
                                    style: IconButton.styleFrom(
                                      backgroundColor: const Color(0xFFC62828)
                                          .withValues(alpha: 0.08),
                                      foregroundColor: const Color(0xFFC62828),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 16,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: priceLabel.replaceAll(' د.ع', ''),
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                      color: AppColors.primary,
                                      height: 1.2,
                                    ),
                                  ),
                                  const TextSpan(
                                    text: ' د.ع',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11.5,
                                      color: Color(0xFF6B7C80),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: statusFg,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    statusLabel,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                      color: statusFg,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (rejection.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFC62828)
                                      .withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFC62828)
                                        .withValues(alpha: 0.12),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'سبب الرفض',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w800,
                                        fontSize: 10.5,
                                        color: Color(0xFFC62828),
                                      ),
                                    ),
                                    Text(
                                      rejection,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                        color: Color(0xFF8A2A2A),
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'تعديل',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                    color: AppColors.primary,
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_left_rounded,
                                  size: 16,
                                  color: AppColors.primary,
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
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: -5,
          child: IgnorePointer(
            child: Container(
              height: 5,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(8),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.primary.withValues(alpha: 0.14),
                    AppColors.primary.withValues(alpha: 0.05),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NewListingFab extends StatelessWidget {
  const _NewListingFab({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: AppColors.primaryGradientLinear,
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.4),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: Color(0x1FFFFFFF),
                child: Icon(Icons.add_rounded, size: 16, color: Colors.white),
              ),
              SizedBox(width: 8),
              Text(
                'إعلان جديد',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyGlobalShoppingState extends StatelessWidget {
  const _EmptyGlobalShoppingState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 100),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.public_outlined,
                size: 34,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'لا توجد إعلانات بعد',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'انشر إعلان تسوق من الخارج من زر «إعلان جديد» ليظهر للمشترين بعد موافقة الإدارة.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                color: AppColors.textSecondary,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'إعلان جديد',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
