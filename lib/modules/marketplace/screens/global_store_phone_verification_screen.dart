import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/global_store.dart';
import '../../../services/supabase_service.dart';

/// توثيق رقم التواصل يدوياً: يولّد Backend الكود ويظهر للأدمن،
/// ثم يدخله صاحب المتجر هنا. لا يتم إرسال الكود عبر OTPIQ.
class GlobalStorePhoneVerificationScreen extends StatefulWidget {
  final GlobalStore store;

  const GlobalStorePhoneVerificationScreen({
    super.key,
    required this.store,
  });

  @override
  State<GlobalStorePhoneVerificationScreen> createState() =>
      _GlobalStorePhoneVerificationScreenState();
}

class _GlobalStorePhoneVerificationScreenState
    extends State<GlobalStorePhoneVerificationScreen> {
  final _codeController = TextEditingController();
  bool _requesting = false;
  bool _verifying = false;
  bool _requested = false;
  String? _expiresAt;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (_requesting) return;
    setState(() {
      _requesting = true;
      _error = null;
    });
    try {
      final result =
          await SupabaseService.requestGlobalStorePhoneVerification();
      if (!mounted) return;
      setState(() {
        _requested = true;
        _expiresAt = result['expiresAt']?.toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إرسال الطلب إلى لوحة الإدارة. سيرسل لك الأدمن الرمز.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_verifying) return;
    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'أدخل رمز التحقق المكوّن من 6 أرقام.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await SupabaseService.verifyGlobalStorePhone(code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم توثيق رقم المتجر بنجاح.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  String _message(Object error) => error
      .toString()
      .replaceFirst('Exception: ', '')
      .replaceFirst('ApiException: ', '');

  @override
  Widget build(BuildContext context) {
    final contact = widget.store.whatsapp ?? widget.store.phone ?? '';
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text(
          'توثيق رقم المتجر',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE8EEF0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'رقم التواصل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  contact,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'بعد طلب الرمز، سيظهر في لوحة الإدارة. يرسله لك الأدمن عبر واتساب أو الاتصال، ثم تدخله هنا.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    height: 1.55,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (!_requested)
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _requesting ? null : _requestCode,
                icon: _requesting
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : const Icon(Icons.mark_email_unread_outlined),
                label: Text(
                  _requesting
                      ? 'جارٍ إنشاء الطلب...'
                      : 'طلب رمز تحقق من الإدارة',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFE082)),
              ),
              child: Text(
                _expiresAt == null
                    ? 'تم إنشاء الطلب. بانتظار إرسال رمز التحقق.'
                    : 'تم إنشاء الطلب. صالح حتى ${DateTime.tryParse(_expiresAt!)?.toLocal()}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: 8,
              ),
              decoration: const InputDecoration(
                labelText: 'رمز التحقق',
                hintText: '000000',
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _verifying ? null : _verifyCode,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _verifying
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : const Text(
                        'تأكيد الرمز',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _requesting ? null : _requestCode,
              child: const Text(
                'لم يصلك الرمز؟ اطلب رمزاً جديداً',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: Colors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
