import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/global_store.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../modules/auth/services/auth_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/guest_gate.dart';
import '../../../widgets/app_image.dart';
import '../widgets/global_store_contact_buttons.dart';
import 'global_store_form_screen.dart';
import 'global_store_products_screen.dart';
import 'global_store_phone_verification_screen.dart';
import 'shopping_shared_widgets.dart';

/// قسم «التسوق من الخارج»: متاجر، وكل متجر يحتوي عدة منتجات. البيع عبر التواصل فقط.
class GlobalShoppingScreen extends StatefulWidget {
  final bool hideBack;

  const GlobalShoppingScreen({super.key, this.hideBack = false});

  @override
  State<GlobalShoppingScreen> createState() => _GlobalShoppingScreenState();
}

class _GlobalShoppingScreenState extends State<GlobalShoppingScreen> {
  final TextEditingController _searchController = TextEditingController();
  late Future<_GlobalStoresPayload> _future;
  bool _searchOpen = false;
  String _query = '';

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

  Future<_GlobalStoresPayload> _load() async {
    final auth = context.read<AuthService>();
    final stores = await SupabaseService.loadCustomerGlobalStores();
    GlobalStore? ownStore;
    if (auth.hasPhoneSession) {
      ownStore = GlobalStore.fromMap(
        (await SupabaseService.loadMyCustomerGlobalStore()) ?? const {},
      );
      if (ownStore.id.isEmpty) {
        ownStore = null;
      } else {
        final currentStore = ownStore;
        for (final store in stores) {
          if (store.id == currentStore.id) {
            ownStore = GlobalStore.fromMap({
              ...currentStore.toMap(),
              'productCount': store.productCount,
            });
            break;
          }
        }
      }
    }
    return _GlobalStoresPayload(stores: stores, ownStore: ownStore);
  }

  void _reload() => setState(() => _future = _load());

  List<GlobalStore> _filtered(List<GlobalStore> stores, GlobalStore? ownStore) {
    final query = _query.trim().toLowerCase();
    final otherStores = stores
        .where((store) => store.id != ownStore?.id)
        .toList(growable: false);
    if (query.isEmpty) return otherStores;
    return otherStores.where((store) {
      return store.storeName.toLowerCase().contains(query) ||
          (store.description ?? '').toLowerCase().contains(query) ||
          (store.address ?? '').toLowerCase().contains(query);
    }).toList(growable: false);
  }

  Future<void> _openStore(GlobalStore store, {required bool isOwner}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            GlobalStoreProductsScreen(store: store, isOwner: isOwner),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openVerification(GlobalStore store) async {
    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => GlobalStorePhoneVerificationScreen(store: store),
      ),
    );
    if (verified == true && mounted) _reload();
  }

  Future<void> _openStoreForm([GlobalStore? store]) async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإنشاء متجر في التسوق من الخارج.',
    )) {
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => GlobalStoreFormScreen(existing: store?.toMap()),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = context.watchAuthProvider().hasPhoneSession;

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          _Header(
            searchOpen: _searchOpen,
            hideBack: widget.hideBack,
            onSearch: () => setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) {
                _searchController.clear();
                _query = '';
              }
            }),
            onMyStore: hasSession ? () => _openStoreFormFromHeader() : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: () => _openStoreForm(),
                icon: const Icon(Icons.add_business_rounded, size: 20),
                label: const Text(
                  'أنشئ متجرك في التسوق من الخارج',
                  style: TextStyle(
                      fontFamily: 'Cairo', fontWeight: FontWeight.w900),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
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
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                decoration: const InputDecoration(
                  hintText: 'ابحث باسم المتجر أو وصفه...',
                  hintStyle: TextStyle(fontFamily: 'Cairo'),
                  prefixIcon: Icon(CupertinoIcons.search, size: 18),
                ),
              ),
            ),
          Expanded(
            child: FutureBuilder<_GlobalStoresPayload>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                if (snapshot.hasError) {
                  return _MessageState(
                    title: 'تعذّر تحميل المتاجر',
                    actionLabel: 'إعادة المحاولة',
                    onAction: _reload,
                  );
                }

                final payload =
                    snapshot.data ?? const _GlobalStoresPayload(stores: []);
                final ownStore = payload.ownStore;
                final stores = _filtered(payload.stores, ownStore);
                if (ownStore == null && stores.isEmpty) {
                  return _MessageState(
                    title: _query.trim().isNotEmpty
                        ? 'لا توجد متاجر مطابقة.'
                        : 'لا توجد متاجر في التسوق من الخارج بعد.\nكن أول من ينشر متجره.',
                    actionLabel: 'إنشاء متجر',
                    onAction: _openStoreForm,
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    final next = _load();
                    setState(() => _future = next);
                    await next;
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                    children: [
                      if (ownStore != null) ...[
                        _SectionTitle(
                            title: 'متجرك', count: ownStore.productCount),
                        _StoreCard(
                          store: ownStore,
                          isOwner: true,
                          onTap: () => _openStore(ownStore, isOwner: true),
                          onEdit: () => _openStoreForm(ownStore),
                          onVerify:
                              ownStore.phoneVerificationStatus == 'verified'
                                  ? null
                                  : () => _openVerification(ownStore),
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (stores.isNotEmpty) ...[
                        const _SectionTitle(title: 'متاجر التسوق من الخارج'),
                        for (final store in stores) ...[
                          _StoreCard(
                            store: store,
                            isOwner: false,
                            onTap: () => _openStore(store, isOwner: false),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openStoreFormFromHeader() async {
    try {
      final raw = await SupabaseService.loadMyCustomerGlobalStore();
      if (!mounted) return;
      if (raw == null || raw.isEmpty) {
        await _openStoreForm();
        return;
      }
      await _openStoreForm(GlobalStore.fromMap(raw));
    } catch (_) {
      if (mounted) await _openStoreForm();
    }
  }
}

class _GlobalStoresPayload {
  final List<GlobalStore> stores;
  final GlobalStore? ownStore;

  const _GlobalStoresPayload({required this.stores, this.ownStore});
}

class _Header extends StatelessWidget {
  final bool searchOpen;
  final bool hideBack;
  final VoidCallback onSearch;
  final VoidCallback? onMyStore;

  const _Header({
    required this.searchOpen,
    required this.hideBack,
    required this.onSearch,
    required this.onMyStore,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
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
                    'التسوق من الخارج',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                Row(
                  children: [
                    ShopBackButton(hide: hideBack, onPrimary: true),
                    const Spacer(),
                    if (onMyStore != null)
                      IconButton(
                        onPressed: onMyStore,
                        tooltip: 'إدارة متجري',
                        icon: const Icon(Icons.storefront_rounded,
                            color: AppColors.accent),
                      ),
                    IconButton(
                      onPressed: onSearch,
                      tooltip: 'بحث',
                      icon: Icon(
                        searchOpen
                            ? CupertinoIcons.xmark
                            : CupertinoIcons.search,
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
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final int? count;

  const _SectionTitle({required this.title, this.count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: AppColors.primary,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Text(
              '($count)',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  final GlobalStore store;
  final bool isOwner;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onVerify;

  const _StoreCard({
    required this.store,
    required this.isOwner,
    required this.onTap,
    this.onEdit,
    this.onVerify,
  });

  @override
  Widget build(BuildContext context) {
    final image = (store.logoImageUrl ?? store.coverImageUrl ?? '').trim();
    final description = (store.description ?? '').trim();
    final address = (store.address ?? '').trim();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 82,
                      height: 82,
                      child: image.isEmpty
                          ? const ColoredBox(
                              color: Color(0xFFE8EEF0),
                              child: Icon(Icons.storefront_rounded,
                                  size: 38, color: AppColors.primary),
                            )
                          : AppImage(imageData: image, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                store.storeName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            if (isOwner)
                              IconButton(
                                onPressed: onEdit,
                                tooltip: 'تعديل المتجر',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.edit_outlined, size: 19),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          store.isOpen ? 'مفتوح للتواصل' : 'مغلق مؤقتاً',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: store.isOpen
                                ? const Color(0xFF2E7D32)
                                : Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${store.productCount} منتج معتمد',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (isOwner &&
                            store.phoneVerificationStatus != 'verified') ...[
                          const SizedBox(height: 6),
                          const Text(
                            'رقم المتجر بانتظار التوثيق',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFB57A00),
                            ),
                          ),
                        ],
                        if (address.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (isOwner && onVerify != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: onVerify,
                    icon: const Icon(Icons.verified_user_outlined, size: 18),
                    label: const Text(
                      'توثيق رقم المتجر',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB57A00),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              GlobalStoreContactButtons(store: store),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _MessageState({required this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.public_off_rounded, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontFamily: 'Cairo', color: Colors.grey, height: 1.5),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
