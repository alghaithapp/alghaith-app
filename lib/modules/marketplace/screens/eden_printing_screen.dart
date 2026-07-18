import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/eden_printing.dart';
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
import '../../../widgets/app_image.dart';
import '../../../widgets/service_navigation_buttons.dart';
import 'product_details_screen.dart';

/// معرض نماذج أعمال مطابع مثبتة (جنة عدن، الغيث للإعلانات، …).
/// الزبائن يتصفحون النماذج ويتواصلون عبر واتساب.
/// كل مطبعة مثبتة تنشر من رقمها فقط.
class EdenPrintingScreen extends StatefulWidget {
  const EdenPrintingScreen({
    super.key,
    this.store,
    this.hideBack = false,
  });

  final EdenPrintingStore? store;
  final bool hideBack;

  EdenPrintingStore get resolvedStore => store ?? EdenPrinting.jannatAden;

  @override
  State<EdenPrintingScreen> createState() => _EdenPrintingScreenState();
}

class _EdenPrintingScreenState extends State<EdenPrintingScreen> {
  late Future<List<ListItem>> _samplesFuture;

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
    final store = widget.resolvedStore;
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
      AuthService auth, CustomerService customer, MerchantService merchant) {
    final store = widget.resolvedStore;
    return store.isOwnerPhone(auth.authPhone) ||
        store.isOwnerPhone(customer.customerPhone) ||
        store.isOwnerPhone(merchant.merchantPhone);
  }

  String? _ownerSessionPhone(
    AuthService auth,
    CustomerService customer,
    MerchantService merchant,
  ) {
    final store = widget.resolvedStore;
    for (final phone in [
      auth.authPhone,
      customer.customerPhone,
      merchant.merchantPhone,
    ]) {
      if (store.isOwnerPhone(phone)) return phone;
    }
    return null;
  }

  Future<void> _openWhatsAppForSample(ListItem sample) async {
    final store = widget.resolvedStore;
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
            'النشر في ${widget.resolvedStore.storeName} مخصص لرقم المطبعة فقط.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final changed = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => _EdenSampleFormScreen(
          store: widget.resolvedStore,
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
    final store = widget.resolvedStore;
    final isOwner = _isOwner(auth, customer, merchant);

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF8F5F2),
      navigationBar: ServiceNavigationBar(
        title: store.storeName,
        hideBack: widget.hideBack,
        trailing: isOwner
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () => _openAddOrEdit(),
                child: const Icon(CupertinoIcons.add_circled_solid, size: 28),
              )
            : null,
      ),
      child: SafeArea(
        child: FutureBuilder<List<ListItem>>(
          future: _samplesFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CupertinoActivityIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'تعذر تحميل نماذج الأعمال.',
                        style: TextStyle(fontFamily: 'Cairo'),
                      ),
                      const SizedBox(height: 12),
                      CupertinoButton(
                        onPressed: _reload,
                        child: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final samples = snapshot.data ?? const <ListItem>[];

            return CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _buildHeader(store, isOwner)),
                if (samples.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmpty(isOwner),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final sample = samples[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: _SampleCard(
                              sample: sample,
                              isOwner: isOwner,
                              onWhatsApp: () => _openWhatsAppForSample(sample),
                              onEdit: () => _openAddOrEdit(sample: sample),
                              onDelete: () => _deleteSample(sample),
                            ),
                          );
                        },
                        childCount: samples.length,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(EdenPrintingStore store, bool isOwner) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AppImage(
              imageData: store.headerImageAsset,
              width: double.infinity,
              height: 180,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2A1A17), Color(0xFF4A3028)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2A1A17).withValues(alpha: 0.2),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFB74D),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'رسمي · الغيث',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2A1A17),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (isOwner)
                      const Text(
                        'وضع الإدارة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          color: Color(0xFFFFCC80),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  store.storeName,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  store.description,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    color: Color(0xFFE8D5C8),
                    height: 1.45,
                  ),
                ),
                if (store.address.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(CupertinoIcons.location_solid,
                          size: 14, color: Color(0xFFFFCC80)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          store.address,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: Color(0xFFD7C4B8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'نماذج الأعمال',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Color(0xFF2A1A17),
            ),
          ),
          if (isOwner) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: CupertinoButton(
                color: const Color(0xFF2A1A17),
                borderRadius: BorderRadius.circular(14),
                padding: EdgeInsets.zero,
                onPressed: () => _openAddOrEdit(),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(CupertinoIcons.add, color: Colors.white, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'إضافة نموذج عمل',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildEmpty(bool isOwner) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            CupertinoIcons.photo_on_rectangle,
            size: 56,
            color: Colors.brown.shade200,
          ),
          const SizedBox(height: 16),
          Text(
            isOwner
                ? 'لا توجد نماذج بعد.\nأضف أول نموذج عمل لعرضه للزبائن.'
                : 'لا توجد نماذج أعمال معروضة حالياً.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              color: Color(0xFF8A7A72),
              height: 1.5,
            ),
          ),
          if (isOwner) ...[
            const SizedBox(height: 20),
            CupertinoButton.filled(
              onPressed: () => _openAddOrEdit(),
              child: const Text('إضافة نموذج'),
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
              child: CupertinoButton(
                color: const Color(0xFF25D366),
                borderRadius: BorderRadius.circular(12),
                onPressed: onWhatsApp,
                child: const Text(
                  'تواصل عبر واتساب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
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
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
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
                      color: Color(0xFF2A1A17),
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
                      color: Color(0xFF6B5C55),
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  height: 46,
                  width: double.infinity,
                  child: CupertinoButton(
                    color: const Color(0xFF25D366),
                    borderRadius: BorderRadius.circular(12),
                    padding: EdgeInsets.zero,
                    onPressed: onWhatsApp,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          CupertinoIcons.chat_bubble_2_fill,
                          color: Colors.white,
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'تواصل عبر واتساب',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (isOwner) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(vertical: 8),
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
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          onPressed: onDelete,
                          child: const Text(
                            'حذف',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFC62828),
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

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF8F5F2),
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
                  border: Border.all(color: const Color(0xFFE8E0DA)),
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
                    : AppImage(
                        imageData: _imageUrl,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: 200,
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
                color: Color(0xFF8A7A72),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: CupertinoButton(
                color: const Color(0xFF2A1A17),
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
