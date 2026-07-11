import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../utils/extensions.dart';
import '../../../../utils/guest_gate.dart';
import '../../../../widgets/location_picker_screen.dart';
import '../../../../widgets/service_navigation_buttons.dart';
import '../../models/salary_cashout_request.dart';
import '../../services/salary_cashout_api.dart';

class SalaryCashoutRequestScreen extends StatefulWidget {
  final bool hideBack;
  final SalaryCashoutServiceKind serviceKind;

  const SalaryCashoutRequestScreen({
    super.key,
    this.hideBack = false,
    this.serviceKind = SalaryCashoutServiceKind.salaryCashout,
  });

  @override
  State<SalaryCashoutRequestScreen> createState() =>
      _SalaryCashoutRequestScreenState();
}

class _SalaryCashoutRequestScreenState
    extends State<SalaryCashoutRequestScreen> {
  final _phoneController = TextEditingController();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _addressController = TextEditingController();
  final _landmarkController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  double? _lat;
  double? _lng;
  String _locationLabel = '';
  bool _submitting = false;
  bool _loadingHistory = true;
  List<SalaryCashoutRequest> _history = const [];

  bool get _isCardTopup =>
      widget.serviceKind == SalaryCashoutServiceKind.cardTopup;

  bool get _hasLocation => _lat != null && _lng != null;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _nameController.dispose();
    _amountController.dispose();
    _addressController.dispose();
    _landmarkController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final rows = await SalaryCashoutApi.myRequests(
        serviceKind: widget.serviceKind,
      );
      if (!mounted) return;
      setState(() {
        _history = rows;
        _loadingHistory = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingHistory = false);
    }
  }

  Future<void> _pickLocation() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      CupertinoPageRoute(
        builder: (_) => const LocationPickerScreen(
          title: 'تحديد موقعك',
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _lat = picked.latitude;
      _lng = picked.longitude;
      _locationLabel = picked.address.trim().isNotEmpty
          ? picked.address
          : '${picked.latitude.toStringAsFixed(5)}, ${picked.longitude.toStringAsFixed(5)}';
    });
  }

  Future<void> _submit() async {
    if (!GuestGate.requireAccount(
      context,
      message: _isCardTopup
          ? 'سجّل دخولك لطلب شحن البطاقة.'
          : 'سجّل دخولك لطلب صرف الراتب المنزلي.',
    )) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_hasLocation) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تحديد موقعك على الخريطة مطلوب')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await SalaryCashoutApi.createRequest(
        serviceKind: widget.serviceKind,
        fullName: _nameController.text.trim(),
        amountIqd: int.parse(_amountController.text.trim()),
        customerLat: _lat!,
        customerLng: _lng!,
        landmark: _landmarkController.text.trim(),
        addressText: _addressController.text.trim(),
        contactPhone: _phoneController.text.trim(),
      );
      if (!mounted) return;
      _amountController.clear();
      _landmarkController.clear();
      _addressController.clear();
      if (_isCardTopup) _phoneController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isCardTopup
                ? 'تم إرسال طلب شحن البطاقة إلى المنفذ'
                : 'تم إرسال الطلب إلى منفذ صرف الرواتب',
          ),
        ),
      );
      await _loadHistory();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF4F7F8),
      navigationBar: ServiceNavigationBar(
        title: widget.serviceKind.titleAr,
        hideBack: widget.hideBack,
      ),
      child: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
            children: [
              _HeroHeader(isCardTopup: _isCardTopup),
              const SizedBox(height: 18),
              _FormSection(
                title: 'بيانات الطلب',
                child: Column(
                  children: [
                    if (_isCardTopup) ...[
                      _LabeledField(
                        label: 'رقم الهاتف',
                        child: TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(11),
                          ],
                          decoration: _fieldDecoration(
                            hint: '07701234567',
                            prefixIcon: CupertinoIcons.phone,
                          ),
                          style: _fieldTextStyle,
                          validator: (value) {
                            final phone = (value ?? '').trim();
                            if (!RegExp(r'^07\d{9}$').hasMatch(phone)) {
                              return 'أدخل رقم هاتف عراقي صحيح (11 رقم)';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    _LabeledField(
                      label: 'الاسم الثلاثي',
                      child: TextFormField(
                        controller: _nameController,
                        textInputAction: TextInputAction.next,
                        decoration: _fieldDecoration(
                          hint: 'الاسم الأول الأوسط اللقب',
                          prefixIcon: CupertinoIcons.person,
                        ),
                        style: _fieldTextStyle,
                        validator: (value) {
                          final parts = (value ?? '')
                              .trim()
                              .split(RegExp(r'\s+'))
                              .where((e) => e.isNotEmpty)
                              .toList();
                          if (parts.length < 3) {
                            return 'أدخل الاسم الثلاثي كاملاً';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    _LabeledField(
                      label: _isCardTopup
                          ? 'المبلغ المطلوب شحنه'
                          : 'المبلغ التقريبي المطلوب سحبه',
                      child: TextFormField(
                        controller: _amountController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: _fieldDecoration(
                          hint: '0',
                          prefixIcon: CupertinoIcons.money_dollar,
                          suffixText: 'د.ع',
                        ),
                        style: _fieldTextStyle.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                        validator: (value) {
                          final amount = int.tryParse(value?.trim() ?? '');
                          if (amount == null || amount <= 0) {
                            return 'أدخل مبلغاً صحيحاً';
                          }
                          return null;
                        },
                      ),
                    ),
                    if (_isCardTopup) ...[
                      const SizedBox(height: 14),
                      _LabeledField(
                        label: 'العنوان كتابةً',
                        child: TextFormField(
                          controller: _addressController,
                          textInputAction: TextInputAction.next,
                          maxLines: 2,
                          decoration: _fieldDecoration(
                            hint: 'المحلة / الزقاق / أقرب معلم...',
                            prefixIcon: CupertinoIcons.home,
                          ),
                          style: _fieldTextStyle,
                          validator: (value) {
                            if ((value ?? '').trim().length < 5) {
                              return 'أدخل العنوان كتابةً';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    _LabeledField(
                      label: 'الموقع على الخريطة',
                      child: _LocationPickerTile(
                        hasLocation: _hasLocation,
                        label: _locationLabel,
                        onTap: _pickLocation,
                      ),
                    ),
                    if (!_isCardTopup) ...[
                      const SizedBox(height: 14),
                      _LabeledField(
                        label: 'أقرب نقطة دالة',
                        optional: true,
                        child: TextFormField(
                          controller: _landmarkController,
                          decoration: _fieldDecoration(
                            hint: 'قرب مول، إشارة، مدرسة...',
                            prefixIcon: CupertinoIcons.flag,
                          ),
                          style: _fieldTextStyle,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: AppColors.accentGradientLinear,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.accent.withValues(alpha: 0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: _submitting ? null : _submit,
                            child: Center(
                              child: _submitting
                                  ? const CupertinoActivityIndicator(
                                      color: Colors.white,
                                    )
                                  : const Text(
                                      'إرسال الطلب',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'طلباتي',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loadingHistory)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CupertinoActivityIndicator()),
                )
              else if (_history.isEmpty)
                const _EmptyHistoryCard()
              else
                ..._history.map((req) => _HistoryCard(request: req)),
            ],
          ),
        ),
      ),
    );
  }
}

const _fieldTextStyle = TextStyle(
  fontFamily: 'Cairo',
  fontSize: 15,
  color: AppColors.textPrimary,
);

InputDecoration _fieldDecoration({
  required String hint,
  required IconData prefixIcon,
  String? suffixText,
}) {
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(
      fontFamily: 'Cairo',
      color: Colors.black.withValues(alpha: 0.28),
      fontSize: 14,
    ),
    prefixIcon: Icon(prefixIcon, color: AppColors.primary.withValues(alpha: 0.7)),
    suffixText: suffixText,
    suffixStyle: const TextStyle(
      fontFamily: 'Cairo',
      fontWeight: FontWeight.w800,
      color: AppColors.primary,
    ),
    filled: true,
    fillColor: const Color(0xFFF7FAFB),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.04)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.error),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.error, width: 1.4),
    ),
  );
}

class _HeroHeader extends StatelessWidget {
  final bool isCardTopup;

  const _HeroHeader({required this.isCardTopup});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            AppColors.primary,
            AppColors.primaryLight,
            Color(0xFF1F7F8C),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              isCardTopup
                  ? CupertinoIcons.creditcard_fill
                  : CupertinoIcons.money_dollar_circle_fill,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isCardTopup ? 'شحن بطاقات' : 'صرف منزلي سريع',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isCardTopup
                      ? 'أرسل طلبك ويصلك المندوب لشحن البطاقة.'
                      : 'مندوب مع جهاز POS يزورك لصرف مستحقاتك.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    height: 1.45,
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  final String title;
  final Widget child;

  const _FormSection({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;
  final bool optional;

  const _LabeledField({
    required this.label,
    required this.child,
    this.optional = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: AppColors.textPrimary,
                  height: 1.35,
                ),
              ),
            ),
            if (optional)
              Text(
                'اختياري',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: Colors.black.withValues(alpha: 0.35),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _LocationPickerTile extends StatelessWidget {
  final bool hasLocation;
  final String label;
  final VoidCallback onTap;

  const _LocationPickerTile({
    required this.hasLocation,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: hasLocation
          ? AppColors.primary.withValues(alpha: 0.06)
          : const Color(0xFFF7FAFB),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasLocation
                  ? AppColors.primary.withValues(alpha: 0.25)
                  : Colors.black.withValues(alpha: 0.04),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: hasLocation
                      ? AppColors.primary
                      : AppColors.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  CupertinoIcons.location_solid,
                  color: hasLocation ? Colors.white : AppColors.accentDark,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasLocation ? 'تم تحديد الموقع' : 'اضغط لتحديد موقعك',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        color: hasLocation
                            ? AppColors.primary
                            : AppColors.textPrimary,
                      ),
                    ),
                    if (hasLocation && label.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                CupertinoIcons.chevron_left,
                size: 16,
                color: Colors.black.withValues(alpha: 0.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHistoryCard extends StatelessWidget {
  const _EmptyHistoryCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Icon(
            CupertinoIcons.doc_text,
            size: 34,
            color: Colors.black.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 10),
          Text(
            'لا توجد طلبات بعد',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              color: Colors.black.withValues(alpha: 0.45),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final SalaryCashoutRequest request;

  const _HistoryCard({required this.request});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  request.statusLabelAr,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    color: AppColors.accentDark,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${request.amountIqd.toPrice()} د.ع',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          if (request.displayPhone.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'الهاتف: ${request.displayPhone}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
            ),
          ],
          if (request.addressText.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'العنوان: ${request.addressText}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
            ),
          ],
          if (request.landmark.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'نقطة دالة: ${request.landmark}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
