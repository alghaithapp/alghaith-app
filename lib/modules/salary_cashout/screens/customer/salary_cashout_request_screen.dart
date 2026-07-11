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
    if (_lat == null || _lng == null) {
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
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: ServiceNavigationBar(
        title: widget.serviceKind.titleAr,
        hideBack: widget.hideBack,
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _isCardTopup
                          ? 'اطلب شحن بطاقتك منزلياً عبر مندوب الخدمة.'
                          : 'اطلب صرف راتبك منزلياً عبر جهاز POS عند بابك.',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        height: 1.5,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_isCardTopup) ...[
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(11),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'رقم الهاتف',
                          hintText: '07701234567',
                          filled: true,
                          fillColor: Color(0xFFF8FAFC),
                          border: OutlineInputBorder(),
                        ),
                        style: const TextStyle(fontFamily: 'Cairo'),
                        validator: (value) {
                          final phone = (value ?? '').trim();
                          if (!RegExp(r'^07\d{9}$').hasMatch(phone)) {
                            return 'أدخل رقم هاتف عراقي صحيح (11 رقم)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _nameController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الثلاثي',
                        filled: true,
                        fillColor: Color(0xFFF8FAFC),
                        border: OutlineInputBorder(),
                      ),
                      style: const TextStyle(fontFamily: 'Cairo'),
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
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: InputDecoration(
                        labelText: _isCardTopup
                            ? 'المبلغ المطلوب شحنه (د.ع)'
                            : 'المبلغ التقريبي المطلوب سحبه (د.ع)',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: const OutlineInputBorder(),
                      ),
                      style: const TextStyle(fontFamily: 'Cairo'),
                      validator: (value) {
                        final amount = int.tryParse(value?.trim() ?? '');
                        if (amount == null || amount <= 0) {
                          return 'أدخل مبلغاً صحيحاً';
                        }
                        return null;
                      },
                    ),
                    if (_isCardTopup) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _addressController,
                        textInputAction: TextInputAction.next,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'العنوان كتابةً',
                          hintText: 'المحلة / الزقاق / أقرب معلم...',
                          filled: true,
                          fillColor: Color(0xFFF8FAFC),
                          border: OutlineInputBorder(),
                        ),
                        style: const TextStyle(fontFamily: 'Cairo'),
                        validator: (value) {
                          if ((value ?? '').trim().length < 5) {
                            return 'أدخل العنوان كتابةً';
                          }
                          return null;
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _pickLocation,
                      icon: const Icon(Icons.location_on_rounded),
                      label: Text(
                        _locationLabel.isEmpty
                            ? 'تحديد الموقع على الخريطة (مطلوب)'
                            : 'تم تحديد الموقع — $_locationLabel',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        side: BorderSide(
                          color: AppColors.accent.withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                    if (!_isCardTopup) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _landmarkController,
                        decoration: const InputDecoration(
                          labelText: 'أقرب نقطة دالة (اختياري)',
                          hintText: 'مثال: قرب مول، إشارة، مدرسة...',
                          filled: true,
                          fillColor: Color(0xFFF8FAFC),
                          border: OutlineInputBorder(),
                        ),
                        style: const TextStyle(fontFamily: 'Cairo'),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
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
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'طلباتي',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 10),
            if (_loadingHistory)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CupertinoActivityIndicator()),
              )
            else if (_history.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'لا توجد طلبات بعد.',
                  style: TextStyle(fontFamily: 'Cairo', color: Colors.grey),
                ),
              )
            else
              ..._history.map((req) => _HistoryCard(request: req)),
          ],
        ),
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
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            request.serviceKind.titleAr,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 12,
              color: Colors.black54,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            request.statusLabelAr,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${request.amountIqd.toPrice()} د.ع',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          if (request.displayPhone.isNotEmpty) ...[
            const SizedBox(height: 4),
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
