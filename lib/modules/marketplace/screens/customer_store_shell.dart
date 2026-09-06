import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../merchant/providers/merchant_provider_context.dart';
import '../../merchant/screens/merchant_orders_screen.dart';
import '../../merchant/screens/merchant_products_screen.dart';
import '../../merchant/screens/merchant_store_settings_screen.dart';
import '../../../widgets/safe_bottom_bar.dart';

/// لوحة إدارة المتجر/المطعم من حساب الزبون (منتجات، طلبات، إعدادات).
class CustomerStoreShell extends StatefulWidget {
  const CustomerStoreShell({
    super.key,
    required this.mode,
  });

  /// `product` أو `restaurant`
  final String mode;

  static Future<void> open(
    BuildContext context, {
    required String mode,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => CustomerStoreShell(mode: mode),
      ),
    );
  }

  @override
  State<CustomerStoreShell> createState() => _CustomerStoreShellState();
}

class _CustomerStoreShellState extends State<CustomerStoreShell> {
  int _index = 0;
  bool _loading = true;
  String? _error;

  String get _serviceId =>
      widget.mode == 'restaurant' ? 'restaurant' : 'product';

  String get _title =>
      widget.mode == 'restaurant' ? 'إدارة مطعمي' : 'إدارة متجري';

  String get _productsLabel =>
      widget.mode == 'restaurant' ? 'المنيو' : 'المنتجات';

  @override
  void initState() {
    super.initState();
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
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل المتجر. تحقق من الاتصال وحاول مجدداً.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
                        index: _index,
                        children: const [
                          MerchantProductsScreen(),
                          MerchantOrdersScreen(showBack: false),
                          MerchantStoreSettingsScreen(embeddedInShell: true),
                        ],
                      ),
                    ),
                  ],
                ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeBottomBar(
              child: BottomNavigationBar(
                currentIndex: _index,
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
