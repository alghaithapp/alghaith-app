import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../services/supabase_service.dart';
import '../providers/merchant_provider_context.dart';

/// إعداد مندوبي التوصيل الخاصين بالمتجر/المطعم.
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
  String _courierMode = 'public';
  final _phoneController = TextEditingController();
  final _nameController = TextEditingController();

  static const _avatarGradients = [
    [Color(0xFF145B66), Color(0xFF1A8A9A)],
    [Color(0xFFDB8E15), Color(0xFFF5A01D)],
    [Color(0xFF5C6BC0), Color(0xFF7986CB)],
    [Color(0xFF00897B), Color(0xFF26A69A)],
  ];

  @override
  void initState() {
    super.initState();
    _syncModeFromMerchant();
    _reload();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _syncModeFromMerchant() {
    final merchant = context.readMerchantProvider();
    _courierMode = merchant.merchantCourierMode;
  }

  int get _approvedCount =>
      _links.where((row) => row['status']?.toString() == 'approved').length;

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
            'تمت إضافة المندوب بنجاح.',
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

  Future<void> _removeCourier(String courierPhone) async {
    setState(() => _busy = true);
    try {
      await SupabaseService.setMerchantCourierStatus(
        courierPhone: courierPhone,
        status: 'removed',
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

  Future<void> _setCourierMode(String mode) async {
    if (_busy || _courierMode == mode) return;
    setState(() => _busy = true);
    try {
      final merchant = context.readMerchantProvider();
      await merchant.updateMerchantStore({
        'courierMode': mode,
        'courier_mode': mode,
      });
      if (!mounted) return;
      setState(() => _courierMode = mode);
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

  String _initial(String name, String phone) {
    final source = name.trim().isNotEmpty ? name.trim() : phone.trim();
    if (source.isEmpty) return 'م';
    return source.substring(0, 1);
  }

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final labels = merchant.merchantActiveLabels;
    final isPrivate = _courierMode == 'private';
    final storeName = merchant.merchantStoreName.trim().isNotEmpty
        ? merchant.merchantStoreName
        : labels.storeLabelAr;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          elevation: 0,
          surfaceTintColor: Colors.white,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'إعداد المندوبين',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: AppColors.primary,
                ),
              ),
              Text(
                '$storeName · ${labels.storeLabelAr}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        body: RefreshIndicator(
          onRefresh: _reload,
          color: AppColors.accent,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              _ModeToggle(
                selected: _courierMode,
                busy: _busy,
                onChanged: _setCourierMode,
              ),
              const SizedBox(height: 14),
              _StatusBanner(
                isPrivate: isPrivate,
                approvedCount: _approvedCount,
              ),
              const SizedBox(height: 18),
              const _SectionTitle('إضافة مندوب'),
              const SizedBox(height: 10),
              _AddCourierCard(
                phoneController: _phoneController,
                nameController: _nameController,
                busy: _busy,
                onSubmit: _invite,
              ),
              const SizedBox(height: 18),
              _SectionTitle(
                'المندوبين',
                trailing: _links.isEmpty
                    ? null
                    : '${_links.length} ${_links.length == 1 ? 'مندوب' : 'مندوبين'}',
              ),
              const SizedBox(height: 10),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.accent),
                  ),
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
                const _EmptyCouriers()
              else
                ...List.generate(_links.length, (index) {
                  final row = _links[index];
                  final phone = row['courierPhone']?.toString() ?? '';
                  final name = (row['displayName']?.toString() ?? '').trim();
                  final status = row['status']?.toString() ?? 'approved';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _CourierCard(
                      name: name,
                      phone: phone,
                      status: status,
                      initial: _initial(name, phone),
                      gradient: _avatarGradients[index % _avatarGradients.length],
                      busy: _busy,
                      onRemove: () => _removeCourier(phone),
                    ),
                  );
                }),
              const SizedBox(height: 12),
              const _TipStrip(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        if (trailing != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFFE4E8EA)),
            ),
            child: Text(
              trailing!,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({
    required this.selected,
    required this.busy,
    required this.onChanged,
  });

  final String selected;
  final bool busy;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ModeOption(
            active: selected == 'public',
            emoji: '🌐',
            title: 'مندوب عام',
            subtitle: 'منصة الغيث',
            onTap: busy ? null : () => onChanged('public'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ModeOption(
            active: selected == 'private',
            emoji: '🏪',
            title: 'مندوب خاص',
            subtitle: 'مندوبيك فقط',
            onTap: busy ? null : () => onChanged('private'),
          ),
        ),
      ],
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.active,
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool active;
  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active
          ? AppColors.primary.withValues(alpha: 0.06)
          : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? AppColors.primary : const Color(0xFFE4E8EA),
              width: active ? 2 : 1.5,
            ),
          ),
          child: Column(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(height: 4),
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 12.5,
                  color: active ? AppColors.primary : AppColors.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w600,
                  fontSize: 10,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.isPrivate,
    required this.approvedCount,
  });

  final bool isPrivate;
  final int approvedCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primaryLight],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'وضع التوصيل الحالي',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isPrivate ? 'مندوبين خاصين' : 'مندوب عام',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isPrivate
                ? 'الطلبات تُعرض فقط للمندوبين المضافين هنا. أضف مندوباً برقم هاتفه ليستلم طلباتك.'
                : 'الطلبات تُعرض لمندوبين منصة الغيث. يمكنك التحويل إلى مندوب خاص في أي وقت.',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          if (isPrivate && approvedCount > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$approvedCount ${_approvedLabel(approvedCount)}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _approvedLabel(int count) {
    if (count == 1) return 'مندوب معتمد';
    if (count == 2) return 'مندوبين معتمدين';
    return 'مندوبين معتمدين';
  }
}

class _AddCourierCard extends StatelessWidget {
  const _AddCourierCard({
    required this.phoneController,
    required this.nameController,
    required this.busy,
    required this.onSubmit,
  });

  final TextEditingController phoneController;
  final TextEditingController nameController;
  final bool busy;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4E8EA)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: phoneController,
            keyboardType: TextInputType.phone,
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              labelText: 'رقم هاتف المندوب',
              labelStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
              hintText: '07XX XXX XXXX',
              filled: true,
              fillColor: AppColors.scaffold,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE4E8EA)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE4E8EA)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: nameController,
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              labelText: 'الاسم (اختياري)',
              labelStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
              hintText: 'مثال: أحمد محمد',
              filled: true,
              fillColor: AppColors.scaffold,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE4E8EA)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE4E8EA)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: AppColors.accentGradientLinear,
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.35),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: FilledButton.icon(
              onPressed: busy ? null : onSubmit,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text(
                'أضف مندوب',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CourierCard extends StatelessWidget {
  const _CourierCard({
    required this.name,
    required this.phone,
    required this.status,
    required this.initial,
    required this.gradient,
    required this.busy,
    required this.onRemove,
  });

  final String name;
  final String phone;
  final String status;
  final String initial;
  final List<Color> gradient;
  final bool busy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E8EA)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                colors: gradient,
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Text(
              initial,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 17,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isNotEmpty ? name : phone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
                if (name.isNotEmpty)
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        phone,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (status == 'pending')
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFE3F2FD),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'طلب انضمام',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                  color: Color(0xFF1565C0),
                ),
              ),
            ),
          IconButton(
            tooltip: 'إزالة',
            onPressed: busy ? null : onRemove,
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
          ),
        ],
      ),
    );
  }
}

class _EmptyCouriers extends StatelessWidget {
  const _EmptyCouriers();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E8EA)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.delivery_dining_outlined,
            size: 40,
            color: AppColors.primary.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 10),
          const Text(
            'لا يوجد مندوبون بعد',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'أضف مندوباً برقم هاتفه ليظهر هنا.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w600,
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _TipStrip extends StatelessWidget {
  const _TipStrip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.18),
          style: BorderStyle.solid,
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 20, color: AppColors.primary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'عند اختيار «مندوب خاص»، تُعرض الطلبات فقط للمندوبين المضافين هنا. '
              'المندوب الذي تضيفه يُفعَّل مباشرة دون حاجة لموافقة.',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w600,
                fontSize: 12,
                height: 1.55,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
