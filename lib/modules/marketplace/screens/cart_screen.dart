import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

import '../providers/customer_checkout_context.dart';
import '../services/customer_checkout_service.dart';
import '../providers/customer_provider_context.dart';
import '../../../core/navigation/customer_navigation.dart';
import '../../../core/ui/app_bottom_nav_style.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../../utils/merchant_profile_fields.dart';
import 'catalog_search_screen.dart';
import 'cart_shared_widgets.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  bool _isCheckingOut = false;
  bool _isApplyingPromo = false;

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _promoController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final checkout = context.checkoutProvider;
      final appliedPromo = checkout.appliedCartPromo;
      if (appliedPromo != null) {
        _promoController.text = appliedPromo.code;
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _notesController.dispose();
    _promoController.dispose();
    super.dispose();
  }

  Future<void> _applyPromoCode(CustomerCheckoutService provider) async {
    if (_isApplyingPromo) return;
    final code = _promoController.text.trim();
    if (provider.appliedCartPromo != null &&
        provider.appliedCartPromo!.code.toUpperCase() == code.toUpperCase()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'كود الخصم مطبّق بالفعل.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    setState(() => _isApplyingPromo = true);
    try {
      final result = await provider.applyCartPromoCode(code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.messageAr,
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: result.success ? const Color(0xFF15803D) : null,
        ),
      );
      if (result.success && result.promo != null) {
        _promoController.text = result.promo!.code;
      }
    } finally {
      if (mounted) setState(() => _isApplyingPromo = false);
    }
  }

  void _onHeaderCartTap(CustomerCheckoutService provider) {
    if (_scrollController.hasClients && _scrollController.offset > 80) {
      unawaited(
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        ),
      );
      return;
    }
    Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => const CatalogSearchScreen()),
    );
  }

  Future<void> _showCheckoutBlocker(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'لا يمكن إتمام الطلب',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسناً', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
  }

  Future<void> _handleCheckout(CustomerCheckoutService checkout) async {
    if (_isCheckingOut || checkout.cart.isEmpty) return;
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإتمام الشراء ومتابعة طلبك.',
    )) {
      return;
    }
    if (MerchantProfileFields.isPlatformNightClosed()) {
      await _showCheckoutBlocker(
        '${MerchantProfileFields.platformNightClosedMessageAr}\nيفتح الطلب من الساعة 9 صباحاً.',
      );
      return;
    }
    setState(() => _isCheckingOut = true);
    try {
      final count = await checkout.checkout(
        deliveryFeeIqd: 0,
        merchantDeliveryFees: {},
        orderNotes: _notesController.text.trim(),
      );
      if (!mounted || count == 0) return;
      await showCupertinoDialog(
        context: context,
        builder: (context) => CupertinoAlertDialog(
          title: const Text('تم تقديم الطلب بنجاح!',
              style: TextStyle(fontFamily: 'Cairo')),
          content: Text(
            'تم إرسال $count ${count == 1 ? 'طلب' : 'طلبات'} للإدارة. يمكنك متابعة حالة الطلب من صفحة الطلبات.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          actions: [
            CupertinoDialogAction(
              child: const Text('حسنًا', style: TextStyle(fontFamily: 'Cairo')),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Bad state: ', '').trim();
      await _showCheckoutBlocker(
        message.isEmpty ? 'تعذر إتمام الطلب حالياً.' : message,
      );
    } finally {
      if (mounted) setState(() => _isCheckingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final checkout = context.watchCheckoutProvider();
    final customer = context.watchCustomerProvider();
    final cart = checkout.cart;
    final restaurantName =
        cart.isNotEmpty ? (cart.first.merchantStoreName ?? 'المطعم') : '';

    final subtotal = checkout.cartTotal;
    final promoDiscount = checkout.cartPromoDiscountIqd;
    final totalAmount = subtotal - promoDiscount;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: cart.isEmpty
            ? _buildEmptyState(checkout)
            : Stack(
                children: [
                  Column(
                    children: [
                      _buildHeader(
                          context, cart.length, restaurantName, checkout),
                      Expanded(
                        child: ListView(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 170),
                          children: [
                            ...cart.map((item) => CartItemCard(
                                  item: item,
                                  isFavorite: customer.isFavoriteId(item.id),
                                  onIncrement: () {
                                    final ok =
                                        checkout.incrementCartItem(item.id);
                                    if (!ok && context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            checkout.lastCartBlockReason ??
                                                'لا يمكن زيادة الكمية حالياً.',
                                            style: const TextStyle(
                                                fontFamily: 'Cairo'),
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  onDecrement: () {
                                    if (item.count > 1) {
                                      checkout.decrementCartItem(item.id);
                                    } else {
                                      checkout.removeFromCart(item.id);
                                    }
                                  },
                                  onFavorite: () =>
                                      customer.toggleFavorite(item.id),
                                )),
                            const SizedBox(height: 12),
                            const SizedBox(height: 24),
                            _buildPromoSection(checkout),
                            const SizedBox(height: 24),
                            _buildOrderSummary(
                              subtotal,
                              promoDiscount,
                              totalAmount,
                              checkout.appliedCartPromo?.labelAr,
                            ),
                            const SizedBox(height: 24),
                            _buildNotesSection(),
                            const SizedBox(height: 24),
                            _buildPaymentNotice(),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _buildStickyCheckoutBar(
                      totalAmount, cart.length, checkout),
                ],
              ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    int count,
    String restaurant,
    CustomerCheckoutService provider,
  ) {
    return Container(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 10,
        bottom: 20,
        left: 16,
        right: 16,
      ),
      color: Colors.white,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CartCircleIconButton(
            icon: Icons.arrow_forward_ios_rounded,
            onTap: () => goToCustomerHome(context),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'سلة المشتريات',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 24,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                  if (count > 0 && restaurant.isNotEmpty)
                    Text(
                      provider.cartHasMultipleMerchants
                          ? '$count ${count == 1 ? 'صنف' : 'أصناف'} من بازار ومطاعم الغيث'
                          : '$count ${count == 1 ? 'صنف' : 'أصناف'} من $restaurant',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              CartCircleIconButton(
                icon: Icons.shopping_cart_outlined,
                onTap: () => _onHeaderCartTap(provider),
              ),
              if (count > 0)
                Positioned(
                  top: -2,
                  left: -2,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(
                      color: cartBrandRed,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPromoSection(CustomerCheckoutService provider) {
    final appliedPromo = provider.appliedCartPromo;
    final discount = provider.cartPromoDiscountIqd;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'كود الخصم',
          style: TextStyle(
              fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 18),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _promoController,
                  enabled: !_isApplyingPromo,
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (_) => _applyPromoCode(provider),
                  decoration: const InputDecoration(
                    hintText: 'أدخل رمز الخصم',
                    hintStyle: TextStyle(
                        fontFamily: 'Cairo', fontSize: 14, color: Colors.grey),
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 72,
                child: CartSmallButton(
                  label: provider.appliedCartPromo != null ? 'إزالة' : 'تطبيق',
                  color: provider.appliedCartPromo != null
                      ? Colors.grey.shade100
                      : AppColors.primary,
                  textColor: provider.appliedCartPromo != null
                      ? Colors.black87
                      : Colors.white,
                  border: provider.appliedCartPromo != null,
                  isLoading: _isApplyingPromo,
                  onTap: () {
                    if (provider.appliedCartPromo != null) {
                      provider.clearCartPromo();
                      _promoController.clear();
                      return;
                    }
                    unawaited(_applyPromoCode(provider));
                  },
                ),
              ),
            ],
          ),
        ),
        if (appliedPromo != null && discount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${appliedPromo.labelAr} (-${discount.toPrice()} \u062f.\u0639)',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: Color(0xFF166534),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildNotesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ملاحظات الطلب',
          style: TextStyle(
              fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 18),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: TextField(
            controller: _notesController,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'ملاحظات إضافية للمطعم أو المندوب',
              hintStyle: TextStyle(
                  fontFamily: 'Cairo', fontSize: 14, color: Colors.grey),
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOrderSummary(
    int subtotal,
    int promoDiscount,
    int total,
    String? promoLabel,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ملخص الطلب',
          style: TextStyle(
              fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 18),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, 8)),
            ],
          ),
          child: Column(
            children: [
              CartSummaryRow(
                  label: 'مجموع سعر المنتجات', value: '${subtotal.toPrice()} د.ع'),
              if (promoDiscount > 0) ...[
                const SizedBox(height: 14),
                CartSummaryRow(
                  label: promoLabel ?? '\u062e\u0635\u0645',
                  value: '-${promoDiscount.toPrice()} د.ع',
                  valueColor: const Color(0xFF15803D),
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(height: 1),
              ),
              CartSummaryRow(
                label: 'المجموع الكلي',
                value: '${total.toPrice()} د.ع',
                isLarge: true,
                valueColor: cartBrandRed,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentNotice() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.payments_outlined, color: AppColors.accent, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الدفع نقداً عند استلام الطلب من المندوب',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: Color(0xFF9A3412)),
                ),
                const SizedBox(height: 4),
                Text(
                  'يرجى تجهيز المبلغ المطلوب عند الاستلام',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: AppColors.accentDark),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStickyCheckoutBar(int total, int count, CustomerCheckoutService provider) {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Container(
            height: 84,
            decoration: BoxDecoration(
              gradient: cartBrandRedGradient,
              borderRadius: BorderRadius.circular(42),
              boxShadow: [
                BoxShadow(
                  color: cartBrandRed.withValues(alpha: 0.45),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(42),
                onTap: _isCheckingOut ? null : () => _handleCheckout(provider),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${total.toPrice()} د.ع',
                            style: const TextStyle(
                              color: Colors.white,
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 22,
                            ),
                          ),
                          Text(
                            '$count ${count == 1 ? 'صنف' : 'أصناف'}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontFamily: 'Cairo',
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      if (_isCheckingOut)
                        const CupertinoActivityIndicator(color: Colors.white)
                      else ...[
                        const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'إتمام الطلب',
                              style: TextStyle(
                                color: Colors.white,
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                              ),
                            ),
                            Text(
                              'الدفع عند الاستلام',
                              style: TextStyle(
                                color: Colors.white70,
                                fontFamily: 'Cairo',
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(CustomerCheckoutService provider) {
    return Column(
      children: [
        _buildHeader(context, 0, '', provider),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: cartBrandRed.withValues(alpha: 0.08),
                          blurRadius: 30,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.shopping_cart_outlined,
                      size: 88,
                      color: cartBrandRed.withValues(alpha: 0.35),
                    ),
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    'سلتك فارغة حالياً',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 26,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'أضف بعض المنتجات للبدء بالتسوق',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.grey.shade600,
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 40),
                  AppBottomNavStyle.primaryActionButton(
                    onPressed: () => goToCustomerHome(context),
                    child: const Text(
                      'استعراض المنتجات',
                      style: TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
