import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/taxi_design_system.dart';
import '../../../../utils/extensions.dart';
import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../utils/taxi_distance_calculator.dart';
import '../../utils/taxi_labels.dart';
import '../../widgets/taxi_plate_badge.dart';

/// شاشة تقييم الكابتن بعد اكتمال الرحلة.
///
/// تصميم جديد بثيم التكسي (أزرق سماوي) يعرض كامل المحتوى دون تمرير،
/// مع لوحة معلومات الرحلة والكابتن في بطاقات مدمجة.
class TaxiRatingScreen extends StatefulWidget {
  final TaxiRequest request;

  const TaxiRatingScreen({super.key, required this.request});

  @override
  State<TaxiRatingScreen> createState() => _TaxiRatingScreenState();
}

class _TaxiRatingScreenState extends State<TaxiRatingScreen> {
  int _selectedStars = 0;
  final _commentController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  String get _ratingLabel {
    switch (_selectedStars) {
      case 0:
        return 'اختر تقييمك';
      case 1:
        return 'سيئة جداً';
      case 2:
        return 'سيئة';
      case 3:
        return 'مقبولة';
      case 4:
        return 'جيدة';
      case 5:
        return 'ممتازة';
      default:
        return '';
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (_selectedStars == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اختر تقييمك أولاً', style: TextStyle(fontFamily: 'Cairo')),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }
    setState(() => _isSubmitting = true);

    final provider = context.read<TaxiProvider>();
    final ok = await provider.rateTrip(
      requestId: widget.request.id,
      rating: _selectedStars,
      comment: _commentController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (ok) {
      // تحديث السجل في الخلفية — لا نُبقي الشاشة منتظرة (سبب تأخير الاختفاء).
      unawaited(provider.loadHistory());
      if (!mounted) return;
      // أغلق شاشة التقييم فقط — لا تخرج المستخدم من خدمة طلب التكسي.
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('شكراً لتقييمك!', style: TextStyle(fontFamily: 'Cairo')),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            provider.error ?? 'تعذر إرسال التقييم',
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
    final driverName = request.driverName?.trim().isNotEmpty == true
        ? request.driverName!.trim()
        : TaxiLabels.theCaptain;

    return PopScope(
      canPop: false,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              // ── خلفية متدرجة بتدرج سماوي هادئ ──
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [TaxiD.turquoisePale, TaxiD.turquoiseSoft],
                    ),
                  ),
                ),
              ),
              // ── فقاعات زخرفية ──
              const Positioned(
                top: -60,
                right: -40,
                child: _DecoBubble(diameter: 180, color: Color(0x1468C828)),
              ),
              const Positioned(
                bottom: 40,
                left: -50,
                child: _DecoBubble(diameter: 150, color: Color(0x0F68C828)),
              ),
              const Positioned(
                top: 160,
                left: -30,
                child: _DecoBubble(diameter: 90, color: Color(0x0A4FA01A)),
              ),

              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Center(
                      child: SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: constraints.maxWidth,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const _SuccessHeader(),
                                  const SizedBox(height: 14),
                                  _DriverChip(
                                    driverName: driverName,
                                    vehicleModel: request.vehicleModelDisplay,
                                    plateNumber: request.plateNumberDisplay,
                                    taxiTypeLabel: request.taxiTypeLabelAr,
                                  ),
                                  const SizedBox(height: 12),
                                  _TripInfoBoard(request: request),
                                  const SizedBox(height: 16),
                                  _StarsRow(
                                    selected: _selectedStars,
                                    enabled: !_isSubmitting,
                                    onChanged: (value) =>
                                        setState(() => _selectedStars = value),
                                    label: _ratingLabel,
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _commentController,
                                    enabled: !_isSubmitting,
                                    maxLines: 2,
                                    maxLength: 500,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 13,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'اكتب ملاحظتك (اختياري)',
                                      hintStyle: TextStyle(
                                        fontFamily: 'Cairo',
                                        color: Colors.grey[400],
                                      ),
                                      filled: true,
                                      fillColor: Colors.white,
                                      counterText: '',
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        borderSide: BorderSide.none,
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 14, vertical: 10),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    height: 52,
                                    child: ElevatedButton(
                                      onPressed:
                                          _isSubmitting ? null : _submit,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        foregroundColor: Colors.white,
                                        disabledBackgroundColor: Colors.white
                                            .withValues(alpha: 0.5),
                                        shadowColor: Colors.transparent,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                        ),
                                      ),
                                      child: Ink(
                                        decoration: BoxDecoration(
                                          gradient: TaxiD.turquoiseGradient,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                        ),
                                        child: _isSubmitting
                                            ? const SizedBox(
                                                width: 24,
                                                height: 24,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : const Center(
                                                child: Text(
                                                  'إرسال التقييم',
                                                  style: TextStyle(
                                                    fontFamily: 'Cairo',
                                                    fontSize: 17,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'سيتم الاحتفاظ بتقييمك بشكل سري ولن يعرف السائق به.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'التقييم مطلوب لإكمال الرحلة وتحسين جودة الخدمة',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DecoBubble extends StatelessWidget {
  final double diameter;
  final Color color;

  const _DecoBubble({required this.diameter, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
      ),
    );
  }
}

/// رأس النجاح: أيقونة + عنوان + سطر فرعي.
class _SuccessHeader extends StatelessWidget {
  const _SuccessHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: TaxiD.turquoiseGradient,
            boxShadow: TaxiD.shadowFloating,
          ),
          child: const Icon(
            Icons.check_rounded,
            color: Colors.white,
            size: 38,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'تمت الرحلة بنجاح',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: TaxiD.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'كيف كانت تجربتك مع الكابتن؟',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13,
            color: Colors.grey[600],
          ),
        ),
      ],
    );
  }
}

/// بطاقة الكابتن المدمجة: صورة + اسم + نوع الخدمة + اللوحة.
class _DriverChip extends StatelessWidget {
  final String driverName;
  final String vehicleModel;
  final String? plateNumber;
  final String taxiTypeLabel;

  const _DriverChip({
    required this.driverName,
    required this.vehicleModel,
    required this.plateNumber,
    required this.taxiTypeLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: TaxiD.surfaceCard(radius: 18),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: TaxiD.turquoiseGradient,
            ),
            alignment: Alignment.center,
            child: Text(
              driverName.isNotEmpty ? driverName[0] : 'س',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 20,
                fontWeight: FontWeight.w900,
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
                  driverName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: TaxiD.textPrimary,
                  ),
                ),
                Text(
                  [
                    if (taxiTypeLabel.isNotEmpty) taxiTypeLabel,
                    if (vehicleModel.isNotEmpty) vehicleModel,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: TaxiD.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (plateNumber != null && plateNumber!.trim().isNotEmpty)
            TaxiPlateBadge(plateNumber: plateNumber!),
        ],
      ),
    );
  }
}

/// لوحة معلومات الرحلة — نفس تصميم لوحة معلومات الرحلة في شاشة الانتظار.
class _TripInfoBoard extends StatelessWidget {
  final TaxiRequest request;

  const _TripInfoBoard({required this.request});

  @override
  Widget build(BuildContext context) {
    final eta = TaxiDistanceCalculator.estimateDrivingDurationSeconds(
        request.billedDistanceKm);
    final etaLabel = TaxiDistanceCalculator.formatDrivingDurationAr(eta);
    final tripLabel = request.isOpenTrip
        ? 'رحلة مفتوحة · عداد'
        : request.isRoundTrip
            ? 'ذهاب وعودة'
            : 'ذهاب فقط';
    final fare = request.displayedFare;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: TaxiD.frosted(radius: 18, opacity: 0.94),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: TaxiD.turquoiseLight.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                tripLabel,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: TaxiD.turquoiseLight,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          _infoRow(Icons.trip_origin, request.pickupAddress,
              TaxiD.turquoiseLight),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Column(
              children: [
                Container(
                  width: 1,
                  height: 4,
                  color: Colors.grey.shade300,
                ),
                const Icon(Icons.arrow_downward,
                    size: 11, color: Color(0xFF9CA3AF)),
                Container(
                  width: 1,
                  height: 4,
                  color: Colors.grey.shade300,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _infoRow(Icons.location_on, request.dropoffAddress,
              const Color(0xFFEF4444)),
          if (request.isRoundTrip) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Column(
                children: [
                  Container(
                    width: 1,
                    height: 4,
                    color: Colors.grey.shade300,
                  ),
                  const Icon(Icons.replay, size: 11, color: TaxiD.turquoiseLight),
                  Container(
                    width: 1,
                    height: 4,
                    color: Colors.grey.shade300,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            _infoRow(Icons.flag_rounded, request.pickupAddress,
                TaxiD.turquoiseLight),
          ],
          const SizedBox(height: 6),
          const TaxiDivider(),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.access_time,
                      size: 13, color: Color(0xFF8A949E)),
                  const SizedBox(width: 4),
                  Text(
                    etaLabel,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: TaxiD.textSecondary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const Icon(Icons.straighten,
                      size: 13, color: Color(0xFF8A949E)),
                  const SizedBox(width: 4),
                  Text(
                    '${request.billedDistanceKm.toStringAsFixed(1)} كم',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: TaxiD.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    fare > 0 ? '${fare.toLocaleString()} د.ع' : 'بالعداد',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: TaxiD.turquoiseLight,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, Color color) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text.trim().isNotEmpty ? text : 'غير محدد',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: TaxiD.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// صف النجوم + نص التقييم.
class _StarsRow extends StatelessWidget {
  final int selected;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final String label;

  const _StarsRow({
    required this.selected,
    required this.enabled,
    required this.onChanged,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (index) {
            final filled = index < selected;
            return GestureDetector(
              onTap: enabled ? () => onChanged(index + 1) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Icon(
                  filled ? Icons.star_rounded : Icons.star_border_rounded,
                  color: filled
                      ? const Color(0xFFFCD400)
                      : Colors.grey.shade300,
                  size: 38,
                  shadows: filled
                      ? [
                          Shadow(
                            color: const Color(0xFFFCD400)
                                .withValues(alpha: 0.35),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: selected > 0
                ? TaxiD.turquoiseLight
                : Colors.grey.shade500,
          ),
        ),
      ],
    );
  }
}
