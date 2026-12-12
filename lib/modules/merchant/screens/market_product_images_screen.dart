import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_image.dart';

/// رقم متجر ماركت الغيث (نفس رقم برنامج الكاشير).
const String kAlghaithMarketStorePhone = '07872117733';

bool isAlghaithMarketPhone(String? phone) {
  final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  return digits.endsWith('7872117733');
}

/// جلسة موظف الإدخال في الماركت — منفصلة عن حساب المستخدم في التطبيق.
class MarketStaffSession {
  static const _tokenKey = 'market_staff_token';
  static const _nameKey = 'market_staff_name';

  static Future<({String token, String name})?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey)?.trim() ?? '';
    if (token.isEmpty) return null;
    return (token: token, name: prefs.getString(_nameKey) ?? '');
  }

  static Future<void> save(String token, String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_nameKey, name);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_nameKey);
  }
}

/// يفتح شاشة الصور لموظف الإدخال: بجلسته المحفوظة أو بعد تسجيل الدخول.
Future<void> openMarketStaffImages(BuildContext context) async {
  final session = await MarketStaffSession.load();
  if (!context.mounted) return;
  await Navigator.of(context, rootNavigator: true).push(
    CupertinoPageRoute(
      builder: (_) => session == null
          ? const MarketStaffLoginScreen()
          : MarketProductImagesScreen(
              staffToken: session.token,
              staffName: session.name,
            ),
    ),
  );
}

/// طلبات /db/kashier: بتوكن الموظف إن وُجد، وإلا بجلسة المدير (صاحب المتجر).
class _KashierApi {
  _KashierApi(this.staffToken);

  final String? staffToken;

  Future<dynamic> get(String path) =>
      staffToken == null ? ApiClient.instance.get(path) : _send('GET', path);

  Future<dynamic> post(String path, Object body) => staffToken == null
      ? ApiClient.instance.post(path, body: body)
      : _send('POST', path, body);

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final uri = Uri.parse('${AppConfig.normalizedDatabaseUrl}$path');
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $staffToken',
    };
    late http.Response res;
    try {
      res = method == 'GET'
          ? await http.get(uri, headers: headers).timeout(AppConfig.apiTimeout)
          : await http
              .post(uri, headers: headers, body: jsonEncode(body))
              .timeout(AppConfig.apiTimeout);
    } catch (_) {
      throw ApiException('تعذّر الاتصال. تحقق من الإنترنت.');
    }
    return _decode(res);
  }
}

dynamic _decode(http.Response res) {
  dynamic data;
  try {
    data = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
  } catch (_) {
    data = null;
  }
  if (res.statusCode >= 200 && res.statusCode < 300) return data;
  final message = data is Map ? data['message']?.toString() : null;
  throw ApiException(
    (message == null || message.isEmpty) ? 'تعذّر تنفيذ الطلب.' : message,
    statusCode: res.statusCode,
  );
}

/// دخول موظف الإدخال (اسم المستخدم وكلمة المرور من برنامج الكاشير).
class MarketStaffLoginScreen extends StatefulWidget {
  const MarketStaffLoginScreen({super.key});

  @override
  State<MarketStaffLoginScreen> createState() => _MarketStaffLoginScreenState();
}

class _MarketStaffLoginScreenState extends State<MarketStaffLoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final username = _user.text.trim();
    final password = _pass.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'اكتب اسم المستخدم وكلمة المرور.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.normalizedDatabaseUrl}/db/kashier/login'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'merchantPhone': kAlghaithMarketStorePhone,
              'username': username,
              'password': password,
            }),
          )
          .timeout(AppConfig.apiTimeout);
      final data = _decode(res);
      final token = data is Map ? data['token']?.toString() ?? '' : '';
      final staff = data is Map && data['staff'] is Map
          ? Map<String, dynamic>.from(data['staff'] as Map)
          : const <String, dynamic>{};
      if (token.isEmpty) throw ApiException('تعذّر تسجيل الدخول.');
      if (staff['role']?.toString() != 'stock') {
        throw ApiException('هذا الحساب ليس حساب موظف إدخال.');
      }
      final name = staff['displayName']?.toString() ?? username;
      await MarketStaffSession.save(token, name);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        CupertinoPageRoute(
          builder: (_) =>
              MarketProductImagesScreen(staffToken: token, staffName: name),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر الاتصال. تحقق من الإنترنت.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('دخول موظف الإدخال',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _user,
            textDirection: TextDirection.ltr,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'اسم المستخدم',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _pass,
            obscureText: true,
            textDirection: TextDirection.ltr,
            onSubmitted: (_) => _login(),
            decoration: const InputDecoration(
              labelText: 'كلمة المرور',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                style: const TextStyle(color: Colors.red, fontFamily: 'Cairo')),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _login,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(50),
            ),
            child: Text(_busy ? 'جاري الدخول…' : 'دخول',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 16)),
          ),
        ],
      ),
    );
  }
}

class _MarketProduct {
  _MarketProduct(Map<String, dynamic> m)
      : id = m['id']?.toString() ?? '',
        name = m['nameAr']?.toString() ?? '',
        barcode = m['barcode']?.toString() ?? '',
        image = m['image']?.toString() ?? '',
        hasImage = m['hasImage'] == true,
        status = m['appStatus']?.toString() ?? '';

  final String id;
  final String name;
  final String barcode;
  final String image;
  final bool hasImage;
  final String status;
}

const _statusLabels = {
  'published': 'منشور',
  'pending': 'بانتظار الموافقة',
  'needs_image': 'ينتظر صورة',
  'rejected': 'مرفوض',
};

/// صور منتجات الماركت: تصوير المنتج أو اختياره من المعرض ورفعه مباشرة.
class MarketProductImagesScreen extends StatefulWidget {
  const MarketProductImagesScreen({super.key, this.staffToken, this.staffName});

  /// null = المدير (صاحب المتجر) بجلسته في التطبيق.
  final String? staffToken;
  final String? staffName;

  @override
  State<MarketProductImagesScreen> createState() =>
      _MarketProductImagesScreenState();
}

class _MarketProductImagesScreenState extends State<MarketProductImagesScreen> {
  late final _api = _KashierApi(widget.staffToken);
  final _search = TextEditingController();
  List<_MarketProduct> _products = const [];
  bool _loading = true;
  bool _onlyMissing = true;
  String? _error;
  final Set<String> _uploading = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _sessionEnded() async {
    if (widget.staffToken == null) return;
    await MarketStaffSession.clear();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      CupertinoPageRoute(builder: (_) => const MarketStaffLoginScreen()),
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.get('/db/kashier/products');
      final list = data is List
          ? data
          : (data is Map && data['products'] is List ? data['products'] as List : const []);
      if (!mounted) return;
      setState(() {
        _products = list
            .whereType<Map>()
            .map((m) => _MarketProduct(Map<String, dynamic>.from(m)))
            .toList();
      });
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) return _sessionEnded();
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر تحميل المنتجات.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<ImageSource?> _askSource() {
    return showCupertinoModalPopup<ImageSource>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx, ImageSource.camera),
            child: const Text('الكاميرا', style: TextStyle(fontFamily: 'Cairo')),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx, ImageSource.gallery),
            child: const Text('المعرض', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
        ),
      ),
    );
  }

  Future<void> _upload(_MarketProduct product) async {
    final source = await _askSource();
    if (source == null) return;
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
    } catch (_) {
      _toast('تعذّر فتح الكاميرا أو المعرض.');
      return;
    }
    if (file == null) return;
    setState(() => _uploading.add(product.id));
    try {
      final bytes = await file.readAsBytes();
      final saved = await _api.post(
        '/db/kashier/products/${Uri.encodeComponent(product.id)}/image',
        {'imageBase64': base64Encode(bytes)},
      );
      if (saved is Map && mounted) {
        final updated = _MarketProduct(Map<String, dynamic>.from(saved));
        setState(() {
          _products = [
            for (final p in _products) p.id == product.id ? updated : p,
          ];
        });
        _toast('تم رفع صورة «${product.name}»');
      }
    } on ApiException catch (e) {
      if (e.statusCode == 401) return _sessionEnded();
      _toast(e.message);
    } catch (_) {
      _toast('تعذّر رفع الصورة.');
    } finally {
      if (mounted) setState(() => _uploading.remove(product.id));
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text, style: const TextStyle(fontFamily: 'Cairo'))),
    );
  }

  List<_MarketProduct> get _visible {
    final q = _search.text.trim().toLowerCase();
    return _products.where((p) {
      if (_onlyMissing && p.hasImage) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) || p.barcode.contains(q);
    }).toList();
  }

  Future<void> _logout() async {
    await MarketStaffSession.clear();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final missing = _products.where((p) => !p.hasImage).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('صور المنتجات',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800)),
        actions: [
          if (widget.staffToken != null)
            IconButton(
              tooltip: 'خروج',
              icon: const Icon(Icons.logout_rounded),
              onPressed: _logout,
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'بحث بالاسم أو الباركود',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('بلا صورة ($missing)',
                      style: const TextStyle(fontFamily: 'Cairo')),
                  selected: _onlyMissing,
                  onSelected: (_) => setState(() => _onlyMissing = true),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('الكل (${_products.length})',
                      style: const TextStyle(fontFamily: 'Cairo')),
                  selected: !_onlyMissing,
                  onSelected: (_) => setState(() => _onlyMissing = false),
                ),
              ],
            ),
          ),
          Expanded(child: _body(visible)),
        ],
      ),
    );
  }

  Widget _body(List<_MarketProduct> visible) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(fontFamily: 'Cairo')),
            TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
          ],
        ),
      );
    }
    if (visible.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(children: const [
          SizedBox(height: 80),
          Center(
            child: Text('لا توجد منتجات',
                style: TextStyle(fontFamily: 'Cairo', color: Colors.grey)),
          ),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        itemCount: visible.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) => _tile(visible[i]),
      ),
    );
  }

  Widget _tile(_MarketProduct p) {
    final busy = _uploading.contains(p.id);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: busy ? null : () => _upload(p),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: p.image.isNotEmpty
                      ? AppImage(imageData: p.image, width: 64, height: 64)
                      : Container(
                          color: Colors.grey.shade100,
                          child: Icon(Icons.image_not_supported_outlined,
                              color: Colors.grey.shade400),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: 'Cairo', fontWeight: FontWeight.w700)),
                    Text(
                      [
                        if (p.barcode.isNotEmpty) p.barcode,
                        _statusLabels[p.status] ?? '',
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              busy
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Icon(
                      p.hasImage
                          ? Icons.change_circle_outlined
                          : Icons.add_a_photo_outlined,
                      color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}
