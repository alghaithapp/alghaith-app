import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../utils/extensions.dart';
import '../../../../utils/helpers.dart';
import '../../models/salary_cashout_request.dart';
import '../../services/salary_cashout_api.dart';

/// طلبات صرف الرواتب الظاهرة لمندوب التوصيل.
class SalaryCourierRequestsScreen extends StatefulWidget {
  final bool embedded;

  const SalaryCourierRequestsScreen({super.key, this.embedded = false});

  @override
  State<SalaryCourierRequestsScreen> createState() =>
      _SalaryCourierRequestsScreenState();
}

class _SalaryCourierRequestsScreenState
    extends State<SalaryCourierRequestsScreen> {
  late Future<List<SalaryCashoutRequest>> _poolFuture;
  late Future<List<SalaryCashoutRequest>> _assignedFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _poolFuture = SalaryCashoutApi.courierPool();
    _assignedFuture = SalaryCashoutApi.courierAssigned();
  }

  Future<void> _refresh() async {
    setState(_reload);
    await Future.wait([_poolFuture, _assignedFuture]);
  }

  @override
  Widget build(BuildContext context) {
    final body = RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'الطلبات المتاحة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<SalaryCashoutRequest>>(
                future: _poolFuture,
                builder: (context, snapshot) {
                  final rows = snapshot.data ?? const [];
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CupertinoActivityIndicator()),
                    );
                  }
                  if (rows.isEmpty) {
                    return const _EmptyBox(text: 'لا توجد طلبات متاحة حالياً');
                  }
                  return Column(
                    children: rows
                        .map(
                          (req) => _CourierCard(
                            request: req,
                            mode: _CourierCardMode.pool,
                            onChanged: _refresh,
                          ),
                        )
                        .toList(),
                  );
                },
              ),
              const SizedBox(height: 20),
              const Text(
                'طلباتي النشطة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<SalaryCashoutRequest>>(
                future: _assignedFuture,
                builder: (context, snapshot) {
                  final rows = (snapshot.data ?? const [])
                      .where((e) => e.statusKey != 'completed')
                      .toList();
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CupertinoActivityIndicator()),
                    );
                  }
                  if (rows.isEmpty) {
                    return const _EmptyBox(text: 'لا توجد طلبات نشطة');
                  }
                  return Column(
                    children: rows
                        .map(
                          (req) => _CourierCard(
                            request: req,
                            mode: _CourierCardMode.assigned,
                            onChanged: _refresh,
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          ),
        );

    if (widget.embedded) {
      return ColoredBox(
        color: const Color(0xFFF2F2F7),
        child: body,
      );
    }

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: const CupertinoNavigationBar(
        middle: Text(
          'صرف رواتب وشحن بطاقة',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
        ),
      ),
      child: SafeArea(child: body),
    );
  }
}

enum _CourierCardMode { pool, assigned }

class _EmptyBox extends StatelessWidget {
  final String text;
  const _EmptyBox({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: const TextStyle(fontFamily: 'Cairo', color: Colors.grey),
      ),
    );
  }
}

class _CourierCard extends StatelessWidget {
  final SalaryCashoutRequest request;
  final _CourierCardMode mode;
  final Future<void> Function() onChanged;

  const _CourierCard({
    required this.request,
    required this.mode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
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
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            request.fullName,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${request.amountIqd.toPrice()} د.ع',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              color: AppColors.accent,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            request.statusLabelAr,
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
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
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => AppHelpers.openExternalMapNavigation(
              latitude: request.customerLat,
              longitude: request.customerLng,
              context: context,
            ),
            icon: const Icon(Icons.navigation_rounded, size: 18),
            label: const Text(
              'التوجه لموقع الزبون',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 8),
          if (mode == _CourierCardMode.pool)
            SizedBox(
              width: double.infinity,
              child: CupertinoButton(
                color: Colors.green,
                padding: const EdgeInsets.symmetric(vertical: 12),
                onPressed: () async {
                  try {
                    await SalaryCashoutApi.courierAccept(request.id);
                    await onChanged();
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('$e')),
                      );
                    }
                  }
                },
                child: Text(
                  request.serviceKind == SalaryCashoutServiceKind.cardTopup
                      ? 'استلام طلب شحن البطاقة'
                      : 'استلام الطلب (جهاز POS + كاش)',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            )
          else ...[
            Row(
              children: [
                if (request.statusKey == 'assigned_courier')
                  Expanded(
                    child: CupertinoButton(
                      color: AppColors.accent,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      onPressed: () async {
                        try {
                          await SalaryCashoutApi.courierSetStatus(
                            request.id,
                            'on_way',
                          );
                          await onChanged();
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('$e')),
                            );
                          }
                        }
                      },
                      child: const Text(
                        'في الطريق',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                if (request.statusKey == 'assigned_courier')
                  const SizedBox(width: 8),
                Expanded(
                  child: CupertinoButton(
                    color: Colors.green,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    onPressed: () async {
                      try {
                        await SalaryCashoutApi.courierSetStatus(
                          request.id,
                          'completed',
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'تم إكمال الطلب — أعد الجهاز للمنفذ',
                              ),
                            ),
                          );
                        }
                        await onChanged();
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('$e')),
                          );
                        }
                      }
                    },
                    child: const Text(
                      'تم السحب وتسليم الكاش',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
