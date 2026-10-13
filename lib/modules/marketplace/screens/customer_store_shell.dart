import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../merchant/providers/merchant_provider_context.dart';
import '../../merchant/screens/merchant_orders_screen.dart';
import '../../merchant/screens/merchant_products_screen.dart';
import '../../merchant/screens/merchant_store_settings_screen.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../../widgets/safe_bottom_bar.dart';

/// لوحة إدارة المتجر/المطعم/المطبعة من حساب الزبون (منتجات، طلبات، إعدادات).
///
/// تُعيد استخدام شاشات التاجر داخلياً (نفس جداول المنتجات/الملف) دون تبديل
/// دور التطبيق إلى تاجر — الواجهة تبقى داخل مسار الزبون.
class CustomerStoreShell extends StatefulWidget {
  const CustomerStoreShell({
    super.key,
    required this.mode,
    this.initialTabIndex = 0,
  });

  /// `product` | `restaurant` | `eden_printing`
  final String mode;

  /// 0 منتجات، ثم الطلبات (إن وُجدت)، ثم الإعدادات.
  final int initialTabIndex;

  static Future<void> open(
    BuildContext context, {
    required String mode,
    int initialTabIndex = 0,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => CustomerStoreShell(
          mode: mode,
          initialTabIndex: initialTabIndex,
        ),
      ),
    );
  }

  @override
  State<CustomerStoreShell> createState() => _CustomerStoreShellState();
}

class _CustomerStoreShellState extends State<CustomerStoreShell> {
  late int _index;
  bool _loading = true;
  String? _error;

  String get _serviceId {
    switch (widget.mode) {
      case 'restaurant':
        return 'restaurant';
      case 'eden_printing':
        return 'eden_printing';
      default:
        return 'product';
    }
  }

  String get _title {
    switch (widget.mode) {
      case 'restaurant':
        return 'إدارة مطعمي';
      case 'eden_printing':
        return 'إدارة مطبعتي';
      default:
        return 'إدارة متجري';
    }
  }

  String get _productsLabel {
    switch (widget.mode) {
      case 'restaurant':
        return 'المنيو';
      case 'eden_printing':
        return 'نماذجي';
      default:
        return 'المنتجات';
    }
  }

  // الطلبات تُدار من لوحة الإدارة — لا تبويب طلبات هنا أيضاً.
  bool get _showOrdersTab =>
      merchantServiceUsesOrderFlow(_serviceId) && !merchantOrdersManagedByAdmin;

  List<Widget> get _tabs {
    final tabs = <Widget>[
      const MerchantProductsScreen(),
      if (_showOrdersTab) const MerchantOrdersScreen(showBack: false),
      const MerchantStoreSettingsScreen(embeddedInShell: true),
    ];
    return tabs;
  }

  @override
  void initState() {
    super.initState();
    _index = widget.initialTabIndex < 0 ? 0 : widget.initialTabIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final phone = auth.authPhone?.trim() ?? '';
    if (phone.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'سجّل دخولك لإدارة متجرك.';
      });
      return;
    }

    try {
      merchant.updateAuthPhone(phone);
      await merchant.prepareCustomerStoreWorkspace(_serviceId);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
      });
    } catch (error, stack) {
      debugPrint('CUSTOMER_STORE_SHELL_BOOTSTRAP: $error\n$stack');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل المتجر. تحقق من الاتصال وحاول مجدداً.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    final navIndex = _index.clamp(0, tabs.length - 1);

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _loading = true;
                                _error = null;
                              });
                              _bootstrap();
                            },
                            child: const Text(
                              'إعادة المحاولة',
                              style: TextStyle(fontFamily: 'Cairo'),
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            child: const Text(
                              'إغلاق',
                              style: TextStyle(fontFamily: 'Cairo'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Column(
                  children: [
                    SafeArea(
                      bottom: false,
                      child: Material(
                        color: Colors.white,
                        elevation: 0.5,
                        child: SizedBox(
                          height: 52,
                          child: Row(
                            children: [
                              IconButton(
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                                icon: const Icon(Icons.close_rounded),
                              ),
                              Expanded(
                                child: Text(
                                  _title,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 48),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: navIndex,
                        children: tabs,
                      ),
                    ),
                  ],
                ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeBottomBar(
              child: BottomNavigationBar(
                currentIndex: navIndex,
                onTap: (i) => setState(() => _index = i),
                type: BottomNavigationBarType.fixed,
                selectedItemColor: AppColors.primary,
                unselectedItemColor: AppColors.textSecondary,
                selectedLabelStyle: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                ),
                items: [
                  BottomNavigationBarItem(
                    icon: const Icon(Icons.inventory_2_outlined),
                    activeIcon: const Icon(Icons.inventory_2_rounded),
                    label: _productsLabel,
                  ),
                  if (_showOrdersTab)
                    const BottomNavigationBarItem(
                      icon: Icon(Icons.receipt_long_outlined),
                      activeIcon: Icon(Icons.receipt_long_rounded),
                      label: 'الطلبات',
                    ),
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.storefront_outlined),
                    activeIcon: Icon(Icons.storefront_rounded),
                    label: 'المتجر',
                  ),
                ],
              ),
            ),
    );
  }
}
