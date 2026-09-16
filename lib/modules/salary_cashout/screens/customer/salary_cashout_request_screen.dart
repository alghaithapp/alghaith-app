import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../utils/extensions.dart';
import '../../../../utils/guest_gate.dart';
import '../../../../utils/helpers.dart';
import '../../../../widgets/location_picker_screen.dart';
import '../../../../widgets/service_navigation_buttons.dart';
import '../../config/salary_cashout_constants.dart';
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
        addressText: _addressController.text.trim(),
        contactPhone: _phoneController.text.trim(),
      );
      if (!mounted) return;
      _amountController.clear();
      _addressController.clear();
      if (_isCardTopup) _phoneController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isCardTopup
                ? 'تم إرسال طلب شحن البطاقة بنجاح'
                : 'تم إرسال طلب صرف الراتب بنجاح',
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

  String get _whatsappMessage => _isCardTopup
      ? 'مرحباً، أريد الاستفسار عن خدمة شحن البطاقة'
      : 'مرحباً، أريد الاستفسار عن خدمة صرف الرواتب';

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
              const SizedBox(height: 14),
              _StepsRow(isCardTopup: _isCardTopup),
              const SizedBox(height: 14),
              _WhatsAppCard(message: _whatsappMessage),
              const SizedBox(height: 14),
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
                          prefixIcon: CupertinoIcons.money_dollar,
                          suffixText: 'د.ع',
                        ),
                        style: _fieldTextStyle.copyWith(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: AppColors.primaryDark,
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
                              color: AppColors.accent.withValues(alpha: 0.38),
                              blurRadius: 20,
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
              const _SectionHead(title: 'طلباتي'),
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
  required IconData prefixIcon,
  String? suffixText,
}) {
  return InputDecoration(
    prefixIcon: Icon(
      prefixIcon,
      color: AppColors.primaryDark.withValues(alpha: 0.75),
    ),
    suffixText: suffixText,
    suffixStyle: const TextStyle(
      fontFamily: 'Cairo',
      fontWeight: FontWeight.w900,
      color: AppColors.primaryDark,
    ),
    filled: true,
    fillColor: const Color(0xFFF7FAFB),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFEEF2F6), width: 1.2),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFEEF2F6), width: 1.2),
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
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            AppColors.primaryDark,
            AppColors.primary,
            Color(0xFF3D8F18),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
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
                  isCardTopup
                      ? 'شحن بطاقات سريع'
                      : 'صرف منزلي سريع وآمن',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 19,
                    height: 1.35,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isCardTopup
                      ? 'أرسل طلبك ويصلك المندوب لشحن بطاقتك في موقعك.'
                      : 'مندوب مع جهاز POS يزورك لصرف مستحقاتك — بدون الذهاب للبنك.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    height: 1.65,
                    fontWeight: FontWeight.w600,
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

class _StepsRow extends StatelessWidget {
  final bool isCardTopup;

  const _StepsRow({required this.isCardTopup});

  @override
  Widget build(BuildContext context) {
    final steps = isCardTopup
        ? const ['أدخل بياناتك', 'حدّد موقعك', 'يُشحن رصيدك']
        : const ['أدخل بياناتك', 'حدّد موقعك', 'يصلك المندوب'];

    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _StepCard(number: i + 1, label: steps[i]),
          ),
        ],
      ],
    );
  }
}

class _StepCard extends StatelessWidget {
  final int number;
  final String label;

  const _StepCard({required this.number, required this.label});

  static const _arabicDigits = ['١', '٢', '٣'];

  @override
  Widget build(BuildContext context) {
    final digit =
        number >= 1 && number <= 3 ? _arabicDigits[number - 1] : '$number';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EDF2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Text(
              digit,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 12,
                color: AppColors.primaryDark,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 10.5,
              height: 1.45,
              color: Color(0xFF667085),
            ),
          ),
        ],
      ),
    );
  }
}

class _WhatsAppCard extends StatelessWidget {
  final String message;

  const _WhatsAppCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8EDF2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              colors: [Color(0xFF1EBE57), Color(0xFF25D366)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF25D366).withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => AppHelpers.launchWhatsApp(
                SalaryCashoutConstants.ownerWhatsApp,
                message,
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chat_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'تواصل معنا عبر واتساب',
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
        ),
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
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8EDF2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
              Text(
                title,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _SectionHead extends StatelessWidget {
  final String title;

  const _SectionHead({required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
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
        Text(
          title,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w900,
            fontSize: 16,
            color: AppColors.primaryDark,
          ),
        ),
      ],
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const _LabeledField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 12.5,
            color: AppColors.textPrimary,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 7),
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
      color: AppColors.primary.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasLocation
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : AppColors.primary.withValues(alpha: 0.45),
              width: 1.5,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  CupertinoIcons.location_solid,
                  color: Colors.white,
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
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasLocation && label.isNotEmpty
                          ? label
                          : 'نحتاج موقعك لإرسال المندوب إليك',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF667085),
                        height: 1.4,
                      ),
                    ),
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
        border: Border.all(color: const Color(0xFFE8EDF2)),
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

  Color _statusBg() {
    if (request.statusKey == 'completed') {
      return const Color(0xFFE8F5E9);
    }
    return AppColors.accent.withValues(alpha: 0.1);
  }

  Color _statusFg() {
    if (request.statusKey == 'completed') {
      return const Color(0xFF2E7D32);
    }
    return AppColors.accentDark;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _statusBg(),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  request.statusLabelAr,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    fontSize: 10.5,
                    color: _statusFg(),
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
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          if (request.displayPhone.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'الهاتف: ${request.displayPhone}',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF667085),
              ),
            ),
          ],
          if (request.addressText.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'العنوان: ${request.addressText}',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF667085),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
