import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../utils/extensions.dart';
import '../../../../utils/helpers.dart';
import '../../models/salary_cashout_request.dart';
import '../../services/salary_cashout_api.dart';

class SalaryOutletShell extends StatefulWidget {
  const SalaryOutletShell({super.key});

  @override
  State<SalaryOutletShell> createState() => _SalaryOutletShellState();
}

class _SalaryOutletShellState extends State<SalaryOutletShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return CupertinoTabScaffold(
      tabBar: CupertinoTabBar(
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.bell),
            label: 'واردة',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.list_bullet),
            label: 'طلباتي',
          ),
        ],
      ),
      tabBuilder: (context, index) {
        return CupertinoTabView(
          builder: (_) => index == 0
              ? const _OutletPendingScreen()
              : const _OutletActiveScreen(),
        );
      },
    );
  }
}

class _OutletPendingScreen extends StatefulWidget {
  const _OutletPendingScreen();

  @override
  State<_OutletPendingScreen> createState() => _OutletPendingScreenState();
}

class _OutletPendingScreenState extends State<_OutletPendingScreen> {
  late Future<List<SalaryCashoutRequest>> _future;

  @override
  void initState() {
    super.initState();
    _future = SalaryCashoutApi.outletPending();
  }

  Future<void> _refresh() async {
    setState(() => _future = SalaryCashoutApi.outletPending());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: const CupertinoNavigationBar(
        middle: Text(
          'طلبات صرف الرواتب',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
        ),
      ),
      child: SafeArea(
        child: FutureBuilder<List<SalaryCashoutRequest>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CupertinoActivityIndicator());
            }
            final rows = snapshot.data ?? const [];
            if (rows.isEmpty) {
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  children: const [
                    SizedBox(height: 120),
                    Center(
                      child: Text(
                        'لا توجد طلبات واردة',
                        style: TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                  ],
                ),
              );
            }
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final req = rows[index];
                  return _OutletRequestCard(
                    request: req,
                    showActions: true,
                    onChanged: _refresh,
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _OutletActiveScreen extends StatefulWidget {
  const _OutletActiveScreen();

  @override
  State<_OutletActiveScreen> createState() => _OutletActiveScreenState();
}

class _OutletActiveScreenState extends State<_OutletActiveScreen> {
  late Future<List<SalaryCashoutRequest>> _future;

  @override
  void initState() {
    super.initState();
    _future = SalaryCashoutApi.outletActive();
  }

  Future<void> _refresh() async {
    setState(() => _future = SalaryCashoutApi.outletActive());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: const CupertinoNavigationBar(
        middle: Text(
          'الطلبات المعتمدة',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
        ),
      ),
      child: SafeArea(
        child: FutureBuilder<List<SalaryCashoutRequest>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CupertinoActivityIndicator());
            }
            final rows = snapshot.data ?? const [];
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: rows.isEmpty ? 1 : rows.length,
                itemBuilder: (context, index) {
                  if (rows.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.only(top: 120),
                      child: Center(
                        child: Text(
                          'لا توجد طلبات بعد',
                          style: TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                    );
                  }
                  return _OutletRequestCard(
                    request: rows[index],
                    showActions: false,
                    onChanged: _refresh,
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _OutletRequestCard extends StatelessWidget {
  final SalaryCashoutRequest request;
  final bool showActions;
  final Future<void> Function() onChanged;

  const _OutletRequestCard({
    required this.request,
    required this.showActions,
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
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${request.amountIqd.toPrice()} د.ع',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              color: AppColors.accent,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            request.statusLabelAr,
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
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
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text(
              'عرض موقع الزبون',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
            ),
          ),
          if (showActions) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: CupertinoButton(
                    color: Colors.red.withValues(alpha: 0.12),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    onPressed: () async {
                      try {
                        await SalaryCashoutApi.outletReject(request.id);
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
                      'رفض',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: CupertinoButton(
                    color: Colors.green,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    onPressed: () async {
                      try {
                        await SalaryCashoutApi.outletAccept(request.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'تم القبول — سيظهر الطلب للمندوبين',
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
                      'موافقة وإرسال للمندوب',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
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
