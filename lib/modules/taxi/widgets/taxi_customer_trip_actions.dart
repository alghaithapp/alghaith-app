import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../models/taxi_request.dart';
import '../providers/taxi_provider.dart';
import 'taxi_cancel_dialog.dart';
import 'taxi_complete_trip_sheet.dart';

/// أزرار بدء العداد / إلغاء / إنهاء الرحلة للزبون — تظهر حسب حالة الطلب.
class TaxiCustomerTripActions extends StatefulWidget {
  final TaxiRequest request;
  final VoidCallback? onTripEnded;

  const TaxiCustomerTripActions({
    super.key,
    required this.request,
    this.onTripEnded,
  });

  @override
  State<TaxiCustomerTripActions> createState() =>
      _TaxiCustomerTripActionsState();
}

class _TaxiCustomerTripActionsState extends State<TaxiCustomerTripActions> {
  bool _busy = false;

  Future<void> _onCancel() async {
    final request = widget.request;
    if (_busy) return;

    final reason = await showTaxiCancelDialog(context);
    if (reason == null || reason.isEmpty || !mounted) return;

    setState(() => _busy = true);
    final provider = context.read<TaxiProvider>();
    final bool ok;
    if (request.canCustomerRequestCancel) {
      ok = await provider.requestTripCancellation(request.id, reason: reason);
    } else {
      ok = await provider.cancelRequest(request.id, reason: reason);
    }
    if (!mounted) return;
    setState(() => _busy = false);

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            request.canCustomerRequestCancel
                ? 'تم إرسال طلب الإلغاء للكابتن'
                : 'تم إلغاء الرحلة',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      widget.onTripEnded?.call();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            provider.error ?? 'تعذر إلغاء الطلب',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _onStartMeter() async {
    final request = widget.request;
    if (!request.canCustomerStartMeter || _busy) return;

    setState(() => _busy = true);
    final provider = context.read<TaxiProvider>();
    final ok = await provider.startOpenTripMeter(request.id);
    if (!mounted) return;
    setState(() => _busy = false);

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم بدء العداد',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            provider.error ?? 'تعذر بدء العداد',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _onComplete() async {
    final request = widget.request;
    if (!request.canCustomerCompleteTrip || _busy) return;

    final confirmed = await showTaxiCompleteTripSheet(
      context,
      pickupAddress: request.pickupAddress,
      dropoffAddress: request.dropoffAddress,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    final provider = context.read<TaxiProvider>();
    final ok = await provider.completeTrip(request.id);
    if (!mounted) return;
    setState(() => _busy = false);

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إنهاء الرحلة',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      widget.onTripEnded?.call();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            provider.error ?? 'تعذر إنهاء الرحلة',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final showStartMeter = request.canCustomerStartMeter;
    final showCancel = request.canCustomerCancel;
    final showComplete = request.canCustomerCompleteTrip;

    if (!showStartMeter && !showCancel && !showComplete) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showStartMeter) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _onStartMeter,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.speed_rounded),
              label: const Text(
                'بدء العداد',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          if (showComplete || showCancel) const SizedBox(height: 10),
        ],
        if (showComplete) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _onComplete,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline),
              label: const Text(
                'أنهيت الرحلة — إكمال الطلب',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          if (showCancel) const SizedBox(height: 10),
        ],
        if (showCancel)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _onCancel,
              icon: const Icon(Icons.cancel_outlined),
              label: const Text(
                'إلغاء الرحلة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
