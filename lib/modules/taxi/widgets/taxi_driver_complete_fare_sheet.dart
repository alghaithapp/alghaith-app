import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';

const _muted = Color(0xFF6B7C80);
const _line = Color(0xFFD7E0E3);
const _warn = Color(0xFF8A5A00);

/// نتيجة تأكيد إنهاء الرحلة من الكابتن: الأجرة المحصّلة.
class TaxiDriverCompleteFareResult {
  final int fare;

  const TaxiDriverCompleteFareResult({required this.fare});
}

/// ورقة إدخال الأجرة وتأكيد التحصيل قبل إنهاء الرحلة.
Future<TaxiDriverCompleteFareResult?> showTaxiDriverCompleteFareSheet(
  BuildContext context, {
  required int suggestedFare,
  bool allowFareEdit = true,
  bool isFreeReturn = false,
  bool allowZeroFare = false,
  String? title,
}) async {
  final result = await showModalBottomSheet<TaxiDriverCompleteFareResult>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x7A0A161C),
    builder: (ctx) => _TaxiDriverCompleteFareSheet(
      suggestedFare: suggestedFare,
      allowFareEdit: allowFareEdit,
      isFreeReturn: isFreeReturn,
      allowZeroFare: allowZeroFare,
      title: title,
    ),
  );
  return result;
}

class _TaxiDriverCompleteFareSheet extends StatefulWidget {
  const _TaxiDriverCompleteFareSheet({
    required this.suggestedFare,
    required this.allowFareEdit,
    required this.isFreeReturn,
    required this.allowZeroFare,
    this.title,
  });

  final int suggestedFare;
  final bool allowFareEdit;
  final bool isFreeReturn;
  final bool allowZeroFare;
  final String? title;

  @override
  State<_TaxiDriverCompleteFareSheet> createState() =>
      _TaxiDriverCompleteFareSheetState();
}

class _TaxiDriverCompleteFareSheetState
    extends State<_TaxiDriverCompleteFareSheet> {
  late final TextEditingController _fareController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final initial = widget.suggestedFare > 0 ? '${widget.suggestedFare}' : '';
    _fareController = TextEditingController(text: initial);
  }

  @override
  void dispose() {
    _fareController.dispose();
    super.dispose();
  }

  int? _parseFare() {
    final raw = _fareController.text.trim().replaceAll(',', '');
    if (raw.isEmpty) return null;
    final value = int.tryParse(raw);
    if (value == null || value < 0) return null;
    return value;
  }

  void _submit() {
    if (widget.isFreeReturn) {
      Navigator.pop(
        context,
        const TaxiDriverCompleteFareResult(fare: 0),
      );
      return;
    }

    final fare = _parseFare();
    if (fare == null) {
      setState(() => _errorText = 'أدخل مبلغ الأجرة بالدينار');
      return;
    }
    if (fare <= 0 && !widget.allowZeroFare) {
      setState(() => _errorText = 'يجب أن يكون المبلغ أكبر من صفر');
      return;
    }
    Navigator.pop(context, TaxiDriverCompleteFareResult(fare: fare));
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final title = widget.title?.trim().isNotEmpty == true
        ? widget.title!.trim()
        : 'إنهاء الرحلة';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, 10, 18, 18 + bottomInset),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD8DEE2),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: Color(0xFF152024),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (widget.isFreeReturn) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'العودة مجانية — لا يوجد مبلغ للتحصيل من الزبون.',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          height: 1.5,
                          color: _muted,
                        ),
                      ),
                    ),
                  ] else ...[
                    const Text(
                      'اكتب الأجرة التي تحصّلها من الزبون لإنهاء الرحلة.',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        height: 1.5,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _fareController,
                      readOnly: !widget.allowFareEdit,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: InputDecoration(
                        hintText: 'مبلغ الأجرة',
                        hintStyle: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w600,
                        ),
                        suffixText: 'د.ع',
                        suffixStyle: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF4F7F8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: _line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: _line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                            width: 1.5,
                          ),
                        ),
                        errorText: _errorText,
                      ),
                      onChanged: (_) {
                        if (_errorText != null) {
                          setState(() => _errorText = null);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Builder(
                      builder: (context) {
                        final preview = _parseFare() ?? widget.suggestedFare;
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF4E5),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _warn.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                preview > 0
                                    ? 'يجب أن تستلم $preview د.ع من الزبون نقداً.'
                                    : 'يجب أن تستلم الأجرة من الزبون نقداً.',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13.5,
                                  height: 1.5,
                                  fontWeight: FontWeight.w700,
                                  color: _warn,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'هل استلمت هذا المبلغ من الزبون؟',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13,
                                  height: 1.45,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      widget.isFreeReturn
                          ? 'إنهاء — العودة مجانية'
                          : 'نعم، استلمت المبلغ وأنهِ الرحلة',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'إلغاء',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w700,
                      ),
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
