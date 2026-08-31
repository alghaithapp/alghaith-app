import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../services/supabase_service.dart';
import '../providers/merchant_provider_context.dart';

/// إدارة مناديب التوصيل الخاصين بالمتجر/المطعم.
class MerchantCouriersScreen extends StatefulWidget {
  const MerchantCouriersScreen({super.key});

  @override
  State<MerchantCouriersScreen> createState() => _MerchantCouriersScreenState();
}

class _MerchantCouriersScreenState extends State<MerchantCouriersScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _links = const [];
  final _phoneController = TextEditingController();
  final _nameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await SupabaseService.getMerchantCouriers();
      if (!mounted) return;
      setState(() {
        _links = rows
            .where((row) => (row['status']?.toString() ?? '') != 'removed')
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _invite() async {
    final phone = PhoneUtils.normalize(_phoneController.text.trim());
    if (!PhoneUtils.isValidIraqiMobile(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أدخل رقم مندوب صالح.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await SupabaseService.inviteMerchantCourier({
        'courierPhone': phone,
        'displayName': _nameController.text.trim(),
      });
      _phoneController.clear();
      _nameController.clear();
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تمت إضافة المندوب لأسطول متجرك.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString(),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(String courierPhone, String status) async {
    setState(() => _busy = true);
    try {
      await SupabaseService.setMerchantCourierStatus(
        courierPhone: courierPhone,
        status: status,
      );
      await _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString(),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'approved':
        return 'معتمد';
      case 'pending':
        return 'بانتظار الموافقة';
      case 'rejected':
        return 'مرفوض';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final isPrivate = merchant.merchantUsesPrivateCouriers;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          title: const Text(
            'إدارة المناديب',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
          ),
          backgroundColor: Colors.white,
          foregroundColor: AppColors.accent,
        ),
        body: RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isPrivate
                      ? 'متجرك يعمل بمناديب خاصين. فقط المندوبون المعتمدون هنا يستلمون طلبات التوصيل.'
                      : 'متجرك حالياً على مندوب عام (منصة الغيث). يمكنك إضافة مناديب خاصين ثم تفعيل الوضع الخاص من إعدادات المتجر.',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'إضافة مندوب',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم هاتف المندوب',
                  labelStyle: TextStyle(fontFamily: 'Cairo'),
                  border: OutlineInputBorder(),
                ),
                style: const TextStyle(fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'الاسم (اختياري)',
                  labelStyle: TextStyle(fontFamily: 'Cairo'),
                  border: OutlineInputBorder(),
                ),
                style: const TextStyle(fontFamily: 'Cairo'),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _busy ? null : _invite,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text(
                  'إضافة للأسطول',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'المناديب المرتبطون',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(
                  _error!,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    color: AppColors.error,
                  ),
                )
              else if (_links.isEmpty)
                const Text(
                  'لا يوجد مندوبون مرتبطون بعد.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    color: AppColors.textSecondary,
                  ),
                )
              else
                ..._links.map((row) {
                  final phone = row['courierPhone']?.toString() ?? '';
                  final name = (row['displayName']?.toString() ?? '').trim();
                  final status = row['status']?.toString() ?? 'pending';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        name.isNotEmpty ? name : phone,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text(
                        '$phone · ${_statusLabel(status)}',
                        style: const TextStyle(fontFamily: 'Cairo'),
                      ),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          if (status == 'pending')
                            IconButton(
                              tooltip: 'موافقة',
                              onPressed: _busy
                                  ? null
                                  : () => _setStatus(phone, 'approved'),
                              icon: const Icon(
                                Icons.check_circle_outline,
                                color: Colors.green,
                              ),
                            ),
                          IconButton(
                            tooltip: 'إزالة',
                            onPressed:
                                _busy ? null : () => _setStatus(phone, 'removed'),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
