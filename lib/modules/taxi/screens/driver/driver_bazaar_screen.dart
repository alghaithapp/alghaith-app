import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../utils/driver_profile_fields.dart';
import '../../../driver/services/driver_service.dart';
import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../utils/taxi_driver_request_actions.dart';
import '../../utils/taxi_labels.dart';
import '../../widgets/driver_to_pickup_away_text.dart';
import '../../widgets/taxi_party_avatar.dart';
import 'driver_trip_screen.dart';

/// صفحة مخصّصة لسائقي تكسي توصيل البازار فقط.
class DriverBazaarScreen extends StatefulWidget {
  const DriverBazaarScreen({super.key});

  @override
  State<DriverBazaarScreen> createState() => _DriverBazaarScreenState();
}

class _DriverBazaarScreenState extends State<DriverBazaarScreen> {
  final _codeController = TextEditingController();
  List<TaxiRequest> _incoming = const [];
  bool _loading = true;
  bool _claiming = false;
  bool _allowed = false;
  bool _checkedAccess = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      final ok = await context.read<TaxiProvider>().isDesignatedBazaarDriver();
      if (!mounted) return;
      setState(() {
        _allowed = ok;
        _checkedAccess = true;
      });
      if (ok) {
        await _refresh();
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _allowed = false;
        _checkedAccess = true;
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final taxi = context.read<TaxiProvider>();
      final list = await taxi.fetchBazaarIncomingRequests();
      await taxi.loadDriverActiveRequest();
      if (!mounted) return;
      setState(() {
        _incoming = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _claimReturn() async {
    final code = _codeController.text.trim();
    if (!RegExp(r'^\d{3}$').hasMatch(code)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أدخل كود العودة المكوّن من 3 أرقام',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      final taxi = context.read<TaxiProvider>();
      final profile = context.read<DriverService>().driverProfile ?? const {};
      final plate = DriverProfileFields.plate(profile).isNotEmpty
          ? DriverProfileFields.plate(profile)
          : (profile['plateNumber'] as String?)?.trim() ?? '';
      final request = await taxi.claimBazaarReturnByCode(
        code,
        driverName: DriverProfileFields.name(profile),
        vehicleModel: DriverProfileFields.vehicle(profile),
        plateNumber: plate,
        driverPhoto: DriverProfileFields.profileImage(profile),
        carImage: DriverProfileFields.carImage(profile),
      );
      if (!mounted) return;
      if (request == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              taxi.error ?? 'تعذر التقاط العودة',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      _codeController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم ربط رحلة العودة — ابدأ التوجّه للزبون',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Colors.green,
        ),
      );
      await _refresh();
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final taxi = context.watch<TaxiProvider>();
    final active = taxi.currentRequest;
    final hasBazaarActive =
        active != null && active.isBazaarDelivery && !active.isCompleted && !active.isCancelled;

    if (_checkedAccess && !_allowed) {
      return Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          title: const Text(
            'تكسي البازار',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
          ),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'هذه الصفحة مخصّصة لكباتن تكسي البازار فقط.\n'
              'يظهر الزر لمن أُضيف رقمهم من لوحة الإدارة.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 15,
                height: 1.6,
                color: Colors.black54,
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: const Text(
          'تكسي البازار',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            _ClaimCodeCard(
              controller: _codeController,
              claiming: _claiming,
              onClaim: _claimReturn,
            ),
            const SizedBox(height: 16),
            if (hasBazaarActive) ...[
              const Text(
                'رحلة البازار النشطة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              DriverActiveTripCard(request: active),
              const SizedBox(height: 16),
            ],
            Text(
              'طلبات الذهاب الواردة (${_incoming.length})',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_incoming.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  children: [
                    Icon(CupertinoIcons.bell_slash, size: 48, color: Colors.grey),
                    SizedBox(height: 12),
                    Text(
                      'لا توجد طلبات بازار واردة الآن',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              )
            else
              ..._incoming.map((req) => _BazaarRequestCard(request: req)),
          ],
        ),
      ),
    );
  }
}

class _ClaimCodeCard extends StatelessWidget {
  final TextEditingController controller;
  final bool claiming;
  final VoidCallback onClaim;

  const _ClaimCodeCard({
    required this.controller,
    required this.claiming,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'التقاط عودة بالكود',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'أدخل كود الزبون المكوّن من 3 أرقام لربط رحلة العودة المجانية من البازار',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 8,
                  ),
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '---',
                    filled: true,
                    fillColor: const Color(0xFFF7F7F7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: claiming ? null : onClaim,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                ),
                child: claiming
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'ربط',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BazaarRequestCard extends StatefulWidget {
  final TaxiRequest request;
  const _BazaarRequestCard({required this.request});

  @override
  State<_BazaarRequestCard> createState() => _BazaarRequestCardState();
}

class _BazaarRequestCardState extends State<_BazaarRequestCard> {
  bool _accepting = false;
  bool _rejecting = false;

  @override
  Widget build(BuildContext context) {
    final req = widget.request;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: const Border(
          top: BorderSide(color: AppColors.primary, width: 3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TaxiPartyAvatar(
                photoUrl: req.customerPhoto,
                displayName: req.customerNameAr,
                radius: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      req.customerNameAr,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'طلب بازار — ${req.requestNumber}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${req.fare} د.ع',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _addr(Icons.trip_origin_rounded, TaxiLabels.driverPickupLabel, req.pickupAddressAr),
          const SizedBox(height: 4),
          DriverToPickupAwayText(
            pickupLat: req.pickupLat,
            pickupLng: req.pickupLng,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
            loadingStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 4),
          _addr(Icons.storefront_rounded, TaxiLabels.driverDropoffLabel, req.dropoffAddressAr),
          const SizedBox(height: 10),
          Text(
            'الذهاب ${req.outboundHalfDue} د.ع · العودة مجانية',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _accepting || _rejecting
                      ? null
                      : () {
                          setState(() => _rejecting = true);
                          unawaited(() async {
                            await handleDriverRejectRequest(context, req);
                            if (mounted) setState(() => _rejecting = false);
                            if (context.mounted) {
                              context
                                  .findAncestorStateOfType<_DriverBazaarScreenState>()
                                  ?._refresh();
                            }
                          }());
                        },
                  child: _rejecting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('رفض', style: TextStyle(fontFamily: 'Cairo')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _accepting ||
                          _rejecting ||
                          context
                              .watch<TaxiProvider>()
                              .isBackendActionPending(req.id)
                      ? null
                      : () {
                          if (context
                              .read<TaxiProvider>()
                              .isBackendActionPending(req.id)) {
                            return;
                          }
                          setState(() => _accepting = true);
                          unawaited(() async {
                            await handleDriverAcceptRequest(context, req);
                            if (mounted) setState(() => _accepting = false);
                            if (context.mounted) {
                              context
                                  .findAncestorStateOfType<_DriverBazaarScreenState>()
                                  ?._refresh();
                            }
                          }());
                        },
                  style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                  child: _accepting ||
                          context
                              .watch<TaxiProvider>()
                              .isBackendActionPending(req.id)
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'قبول',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _addr(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: Colors.grey,
                ),
              ),
              Text(
                value,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
