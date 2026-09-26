import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/eden_printing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../auth/services/auth_service.dart';
import '../../../providers/app_provider.dart';
import '../providers/customer_provider_context.dart';
import '../services/customer_service.dart';
import '../../merchant/providers/merchant_provider_context.dart';
import '../../merchant/services/merchant_service.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/guest_gate.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../../../widgets/internal_contact_buttons.dart';
import '../../../widgets/service_navigation_buttons.dart';
import '../../../widgets/whatsapp_icon.dart';
import 'product_details_screen.dart';
import 'shopping_shared_widgets.dart';

/// بروفايل مطبعة/دعاية + نماذج أعمال (مثبتة أو مسجّلة).
class EdenPrintingScreen extends StatefulWidget {
  const EdenPrintingScreen({
    super.key,
    this.store,
    this.profile,
    this.hideBack = false,
  });

  final EdenPrintingStore? store;
  final Map<String, dynamic>? profile;
  final bool hideBack;

  @override
  State<EdenPrintingScreen> createState() => _EdenPrintingScreenState();
}

class _EdenPrintingScreenState extends State<EdenPrintingScreen> {
  late Future<List<ListItem>> _samplesFuture;

  Map<String, dynamic> get _profile {
    final map = Map<String, dynamic>.from(widget.profile ?? const {});
    final store = _pinnedStore;
    if (store == null) return map;
    map.putIfAbsent('name', () => store.storeName);
    map.putIfAbsent('store_name', () => store.storeName);
    map.putIfAbsent('phone', () => store.ownerPhone);
    map.putIfAbsent('description', () => store.description);
    if (store.address.isNotEmpty) {
      map.putIfAbsent('address', () => store.address);
    }
    map.putIfAbsent('cover_image_url', () => store.headerImageAsset);
    map.putIfAbsent('logo_image_url', () => store.coverImageAsset);
    map.putIfAbsent('is_open', () => true);
    map.putIfAbsent('primary_service_id', () => EdenPrinting.categoryId);
    return map;
  }

  EdenPrintingStore? get _pinnedStore =>
      widget.store ?? EdenPrinting.storeForProfile(widget.profile);

  EdenPrintingStore get _managementStore {
    final pinned = _pinnedStore;
    if (pinned != null) return pinned;
    final profile = _profile;
    final phone = MerchantProfileFields.merchantInternalContactPhone(profile);
    final digits = EdenPrinting.digitsOnly(phone);
    final core = digits.length >= 10
        ? digits.substring(digits.length - 10)
        : (digits.isEmpty ? '0000000000' : digits);
    final name = MerchantProfileFields.name(profile);
    return EdenPrintingStore(
      id: 'registered_$core',
      storeName: name.isNotEmpty ? name : 'مطبعة',
      ownerPhone: phone.isNotEmpty ? phone : '0',
      ownerPhoneCore: core,
      description: profile['description']?.toString() ?? '',
      address: MerchantProfileFields.addressFromMap(profile),
    );
  }

  String get _storeName {
    final name = MerchantProfileFields.name(_profile);
    if (name.isNotEmpty) return name;
    return _managementStore.storeName;
  }

  String get _kindLabel {
    final pinned = _pinnedStore;
    if (pinned != null) return pinned.kindLabel;
    final blob =
        '$_storeName ${_profile['description'] ?? ''}'.toLowerCase();
    if (blob.contains('دعاي') ||
        blob.contains('اعلان') ||
        blob.contains('إعلان')) {
      return 'دعاية وإعلان';
    }
    return 'مطبعة';
  }

  String get _typeLine => '$_kindLabel · مطابع وإعلانات';

  String get _contactPhone {
    final pinned = _pinnedStore;
    if (pinned != null) return pinned.ownerPhone;
    final visible = MerchantProfileFields.customerVisiblePhone(_profile);
    if (visible.isNotEmpty) return visible;
    return MerchantProfileFields.merchantInternalContactPhone(_profile);
  }

  String get _whatsappPhone {
    final wa = MerchantProfileFields.customerVisibleWhatsApp(_profile);
    if (wa.isNotEmpty) return wa;
    return _contactPhone;
  }

  @override
  void initState() {
    super.initState();
    _samplesFuture = _loadSamples();
  }

  Future<List<ListItem>> _loadSamples() async {
    final rows = await SupabaseService.loadCatalog(
      category: EdenPrinting.categoryId,
    );
    if (!mounted) return const [];
    final customer = context.read<CustomerService>();
    final store = _managementStore;
    return rows
        .where(
          (row) => store.isOwnerPhone(
            row['phone']?.toString() ?? row['merchant_phone']?.toString(),
          ),
        )
        .map(customer.catalogItemFromRow)
        .toList();
  }

  void _reload() {
    setState(() {
      _samplesFuture = _loadSamples();
    });
  }

  bool _isOwner(
    AuthService auth,
    CustomerService customer,
    MerchantService merchant,
  ) {
    final store = _managementStore;
    return store.isOwnerPhone(auth.authPhone) ||
        store.isOwnerPhone(customer.customerPhone) ||
        store.isOwnerPhone(merchant.merchantPhone);
  }

  String? _ownerSessionPhone(
    AuthService auth,
    CustomerService customer,
    MerchantService merchant,
  ) {
    final store = _managementStore;
    for (final phone in [
      auth.authPhone,
      customer.customerPhone,
      merchant.merchantPhone,
    ]) {
      if (store.isOwnerPhone(phone)) return phone;
    }
    return null;
  }

  Future<void> _openWhatsApp() async {
    final target = _whatsappPhone;
    if (target.isEmpty) return;
    await AppHelpers.launchWhatsApp(target, 'مرحباً $_storeName');
  }

  Future<void> _openWhatsAppForSample(ListItem sample) async {
    final store = _managementStore;
    await AppHelpers.launchWhatsApp(
      store.ownerPhone,
      EdenPrinting.whatsappMessageForSample(
        storeName: store.storeName,
        name: sample.nameAr,
        description: sample.descriptionAr,
      ),
    );
  }

  Future<void> _openAddOrEdit({ListItem? sample}) async {
    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final customer = context.customerProvider;
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك برقم المطبعة لإدارة النماذج.',
    )) {
      return;
    }
    if (!_isOwner(auth, customer, merchant)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'النشر في $_storeName مخصص لرقم المطبعة فقط.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final changed = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => _EdenSampleFormScreen(
          store: _managementStore,
          sample: sample,
        ),
      ),
    );
    if (changed == true && mounted) _reload();
  }

  Future<void> _deleteSample(ListItem sample) async {
    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final customer = context.customerProvider;
    final phone = _ownerSessionPhone(auth, customer, merchant);
    if (phone == null) return;

    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('حذف النموذج'),
        content: Text('هل تريد حذف «${sample.nameAr}»؟'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await SupabaseService.deleteMerchantProduct(sample.id, phone: phone);
      if (mounted) _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذر الحذف: $error',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watchAuthProvider();
    final merchant = context.watchMerchantProvider();
    final customer = context.watchCustomerProvider();
    final isOwner = _isOwner(auth, customer, merchant);
    final profile = _profile;
    final description = profile['description']?.toString().trim() ?? '';
    final isOpen = MerchantProfileFields.isAcceptingCustomerCalls(profile);
    final hours = MerchantProfileFields.workingHoursLabel(profile);
    final address = MerchantProfileFields.addressFromMap(profile);
    final phone = _contactPhone;
    final coverRef = ImageStorageService.merchantUploadedImageRef(
      profile['cover_image_url'] ??
          profile['coverImageBase64'] ??
          _pinnedStore?.headerImageAsset,
    );
    final logoRef = ImageStorageService.merchantUploadedImageRef(
      profile['logo_image_url'] ??
          profile['logoImageBase64'] ??
          profile['profile_image_url'] ??
          profile['profile_image_base64'] ??
          _pinnedStore?.coverImageAsset,
    );
    final canWhatsApp = _whatsappPhone.isNotEmpty;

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
                          'مطابع وإعلانات',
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
                          if (isOwner)
                            IconButton(
                              onPressed: () => _openAddOrEdit(),
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                color: AppColors.accent,
                              ),
                              tooltip: 'إضافة نموذج',
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<ListItem>>(
              future: _samplesFuture,
              builder: (context, snapshot) {
                final loading =
                    snapshot.connectionState == ConnectionState.waiting;
                final samples = snapshot.data ?? const <ListItem>[];

                return ListView(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFFE8EEF0)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x10000000),
                            blurRadius: 14,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              ClipRRect(
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(22),
                                ),
                                child: SizedBox(
                                  height: 168,
                                  width: double.infinity,
                                  child: coverRef != null &&
                                          coverRef.toString().trim().isNotEmpty
                                      ? AppImage(
                                          imageData: coverRef,
                                          fit: BoxFit.cover,
                                        )
                                      : ColoredBox(
                                          color: AppColors.primary
                                              .withValues(alpha: 0.12),
                                          child: const Center(
                                            child: Icon(
                                              Icons.print_rounded,
                                              size: 48,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              Positioned(
                                bottom: -36,
                                right: 16,
                                child: Container(
                                  width: 84,
                                  height: 84,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 3,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.12),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(15),
                                    child: logoRef != null &&
                                            logoRef
                                                .toString()
                                                .trim()
                                                .isNotEmpty
                                        ? AppImage(
                                            imageData: logoRef,
                                            width: 84,
                                            height: 84,
                                            fit: BoxFit.cover,
                                          )
                                        : ColoredBox(
                                            color: AppColors.primary
                                                .withValues(alpha: 0.1),
                                            child: const Icon(
                                              Icons.print_rounded,
                                              color: AppColors.primary,
                                              size: 36,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 44),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _storeName,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 20,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _typeLine,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF7A8A8D),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isOpen
                                        ? AppColors.primary
                                        : const Color(0xFF6B7280),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    isOpen ? 'مفتوح الآن' : 'مغلق',
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                if (description.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  Text(
                                    description,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 13.5,
                                      height: 1.55,
                                      color: Color(0xFF374151),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                _infoTile(
                                  Icons.access_time_rounded,
                                  'الدوام',
                                  hours,
                                ),
                                if (address.trim().isNotEmpty)
                                  _infoTile(
                                    Icons.location_on_outlined,
                                    'الموقع',
                                    address,
                                  ),
                                if (phone.isNotEmpty)
                                  _infoTile(
                                    Icons.phone_outlined,
                                    'الهاتف',
                                    phone,
                                  ),
                                const SizedBox(height: 14),
                                if (canWhatsApp) ...[
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton.icon(
                                      onPressed: _openWhatsApp,
                                      icon: const WhatsAppIcon(size: 18),
                                      label: const Text(
                                        'واتساب',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                        ),
                                      ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF25D366),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 13,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (phone.isNotEmpty)
                                  InternalContactButtons.store(
                                    merchantPhone: phone,
                                    storeName: _storeName,
                                    merchantProfile: profile,
                                    chatLabel: 'مراسلة',
                                    callLabel: 'اتصال',
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'التطبيق وسيط للتواصل فقط',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Icon(
                          Icons.photo_library_outlined,
                          size: 20,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'نماذج الأعمال',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        if (isOwner)
                          TextButton.icon(
                            onPressed: () => _openAddOrEdit(),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text(
                              'إضافة',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.primary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CupertinoActivityIndicator()),
                      )
                    else if (snapshot.hasError)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Column(
                          children: [
                            const Text(
                              'تعذر تحميل نماذج الأعمال.',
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
                      )
                    else if (samples.isEmpty)
                      _buildEmpty(isOwner)
                    else if (samples.length <= 4)
                      SizedBox(
                        height: 132,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: samples.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 10),
                          itemBuilder: (context, index) {
                            final sample = samples[index];
                            final image =
                                (sample.imageBase64?.trim().isNotEmpty == true)
                                    ? sample.imageBase64!
                                    : sample.image;
                            return GestureDetector(
                              onTap: () {
                                Navigator.of(context).push(
                                  CupertinoPageRoute(
                                    builder: (_) => ProductDetailsScreen(
                                      item: sample,
                                      footer: SizedBox(
                                        width: double.infinity,
                                        child: FilledButton(
                                          onPressed: () =>
                                              _openWhatsAppForSample(sample),
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF25D366),
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 14,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          child: const Text(
                                            'تواصل عبر واتساب',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: SizedBox(
                                  width: 168,
                                  height: 132,
                                  child: AppImage(
                                    imageData: image,
                                    fit: BoxFit.cover,
                                    width: 168,
                                    height: 132,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      )
                    else
                      for (final sample in samples)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _SampleCard(
                            sample: sample,
                            isOwner: isOwner,
                            onWhatsApp: () => _openWhatsAppForSample(sample),
                            onEdit: () => _openAddOrEdit(sample: sample),
                            onDelete: () => _deleteSample(sample),
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoTile(IconData icon, String label, String value) {
    if (value.trim().isEmpty || value == 'غير محدد') {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.only(bottom: 8),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0xFFE8EEF0)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF7A8A8D),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      height: 1.35,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(bool isOwner) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
      child: Column(
        children: [
          Icon(
            Icons.photo_library_outlined,
            size: 48,
            color: AppColors.primary.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 12),
          Text(
            isOwner
                ? 'لا توجد نماذج بعد.\nأضف أول نموذج عمل لعرضه للزبائن.'
                : 'لا توجد نماذج أعمال معروضة حالياً.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              color: Color(0xFF7A8A8D),
              height: 1.5,
            ),
          ),
          if (isOwner) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _openAddOrEdit(),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text(
                'إضافة نموذج',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SampleCard extends StatelessWidget {
  const _SampleCard({
    required this.sample,
    required this.isOwner,
    required this.onWhatsApp,
    required this.onEdit,
    required this.onDelete,
  });

  final ListItem sample;
  final bool isOwner;
  final VoidCallback onWhatsApp;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final image = (sample.imageBase64?.trim().isNotEmpty == true)
        ? sample.imageBase64!
        : sample.image;
    void openDetails() {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ProductDetailsScreen(
            item: sample,
            footer: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onWhatsApp,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'تواصل عبر واتساب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x10000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 11,
            child: GestureDetector(
              onTap: openDetails,
              child: AppImage(
                imageData: image,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: openDetails,
                  child: Text(
                    sample.nameAr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (sample.descriptionAr.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    sample.descriptionAr,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      color: Color(0xFF6B7280),
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onWhatsApp,
                    icon: const WhatsAppIcon(size: 18),
                    label: const Text(
                      'تواصل عبر واتساب',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                if (isOwner) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: onEdit,
                          child: const Text(
                            'تعديل',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextButton(
                          onPressed: onDelete,
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFC62828),
                          ),
                          child: const Text(
                            'حذف',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w700,
                            ),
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
    );
  }
}

class _EdenSampleFormScreen extends StatefulWidget {
  const _EdenSampleFormScreen({
    required this.store,
    this.sample,
  });

  final EdenPrintingStore store;
  final ListItem? sample;

  @override
  State<_EdenSampleFormScreen> createState() => _EdenSampleFormScreenState();
}

class _EdenSampleFormScreenState extends State<_EdenSampleFormScreen> {
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  String? _imageUrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final sample = widget.sample;
    if (sample != null) {
      _nameController.text = sample.nameAr;
      _descController.text = sample.descriptionAr;
      _imageUrl = (sample.imageBase64?.trim().isNotEmpty == true)
          ? sample.imageBase64
          : (sample.image.startsWith('http') ? sample.image : null);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) {
      setState(() => _imageUrl = url);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    final description = _descController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أدخل اسم النموذج.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    if (_imageUrl == null || _imageUrl!.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أضف صورة للنموذج.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final customer = context.customerProvider;
    String? phone;
    for (final candidate in [
      auth.authPhone,
      customer.customerPhone,
      merchant.merchantPhone,
    ]) {
      if (widget.store.isOwnerPhone(candidate)) {
        phone = candidate;
        break;
      }
    }
    if (phone == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يجب تسجيل الدخول برقم المطبعة.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final id =
          widget.sample?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
      final imageFields = ImageStorageService.productImageFields(
        _imageUrl,
        fallbackAsset: widget.store.headerImageAsset,
      );
      await SupabaseService.saveMerchantProduct(phone, {
        'id': id,
        'name_ar': name,
        'name_en': name,
        'description_ar': description,
        'description_en': description,
        'price': 0,
        'category': EdenPrinting.categoryId,
        'service_id': EdenPrinting.categoryId,
        'category_label_ar': 'نموذج عمل',
        'category_label_en': 'Work sample',
        'is_available': true,
        'is_approved': true,
        ...imageFields,
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذر الحفظ: $error',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeImage() => setState(() => _imageUrl = null);

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: AppColors.scaffold,
      navigationBar: ServiceNavigationBar(
        title: widget.sample == null ? 'إضافة نموذج' : 'تعديل نموذج',
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GestureDetector(
              onTap: _saving ? null : _pickImage,
              child: Container(
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE8EEF0)),
                ),
                clipBehavior: Clip.antiAlias,
                child: _imageUrl == null
                    ? const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(CupertinoIcons.camera, size: 36),
                          SizedBox(height: 8),
                          Text(
                            'اضغط لإضافة صورة النموذج',
                            style: TextStyle(fontFamily: 'Cairo'),
                          ),
                        ],
                      )
                    : Stack(
                        children: [
                          Positioned.fill(
                            child: AppImage(
                              imageData: _imageUrl,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: 200,
                            ),
                          ),
                          Positioned(
                            top: 10,
                            left: 10,
                            child:
                                ImageRemoveButton(onRemove: _removeImage),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'اسم النموذج',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            CupertinoTextField(
              controller: _nameController,
              placeholder: 'مثال: فلكس واجهة محل',
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'الوصف',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            CupertinoTextField(
              controller: _descController,
              placeholder: 'وصف مختصر للنموذج (بدون سعر)',
              maxLines: 4,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'السعر يُتفق عليه عبر واتساب بعد تواصل الزبون.',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: Color(0xFF7A8A8D),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: CupertinoButton(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(14),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : Text(
                        widget.sample == null ? 'نشر النموذج' : 'حفظ التعديلات',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
