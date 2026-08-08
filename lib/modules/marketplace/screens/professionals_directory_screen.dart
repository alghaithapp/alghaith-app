import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/whatsapp_icon.dart';
import 'shopping_shared_widgets.dart';

enum _ProfessionalsFilter { all, available, baghdad, nearby }

class ProfessionalsDirectoryScreen extends StatefulWidget {
  final ServiceCategory profession;

  const ProfessionalsDirectoryScreen({
    super.key,
    required this.profession,
  });

  @override
  State<ProfessionalsDirectoryScreen> createState() =>
      _ProfessionalsDirectoryScreenState();
}

class _ProfessionalsDirectoryScreenState
    extends State<ProfessionalsDirectoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _futureProfiles;
  _ProfessionalsFilter _filter = _ProfessionalsFilter.all;
  bool _searchOpen = false;

  @override
  void initState() {
    super.initState();
    _futureProfiles = _loadProfiles();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadProfiles() {
    return SupabaseService.loadProfessionalProfiles(
      professionId: widget.profession.id,
    );
  }

  void _reload() {
    setState(() {
      _futureProfiles = _loadProfiles();
    });
  }

  String _profileName(Map<String, dynamic> profile) {
    final storeName = profile['store_name']?.toString().trim();
    final fullName = profile['full_name']?.toString().trim();
    final professionalInfo = profile['professional_info'];
    final infoName = professionalInfo is Map
        ? (professionalInfo['name']?.toString().trim() ?? '')
        : '';
    const fallback = 'مهني';
    return [storeName, infoName, fullName]
            .where((value) => value != null && value.trim().isNotEmpty)
            .map((value) => value!.trim())
            .firstOrNull ??
        fallback;
  }

  String _profileDescription(Map<String, dynamic> profile) {
    final description = profile['description']?.toString().trim();
    if (description != null && description.isNotEmpty) {
      return description;
    }
    final professionalInfo = profile['professional_info'];
    if (professionalInfo is Map) {
      final info = professionalInfo['description']?.toString().trim();
      if (info != null && info.isNotEmpty) return info;
    }
    return 'متاح للتواصل مباشرة عبر واتساب';
  }

  String _profileWhatsapp(Map<String, dynamic> profile) {
    return MerchantProfileFields.professionalWhatsApp(profile).trim();
  }

  String _profilePhone(Map<String, dynamic> profile) {
    return MerchantProfileFields.merchantInternalContactPhone(profile).trim();
  }

  String _typeLine(Map<String, dynamic> profile) {
    final profession = widget.profession.titleAr.trim();
    final info = profile['professional_info'];
    String? experience;
    if (info is Map) {
      experience = (info['experience'] ?? info['experience_years'] ?? info['years'])
          ?.toString()
          .trim();
    }
    experience ??=
        (profile['experience'] ?? profile['experience_years'])?.toString().trim();
    if (experience != null && experience.isNotEmpty) {
      final digits = experience.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.isNotEmpty) {
        return '$profession · خبرة +$digits سنوات';
      }
      return '$profession · $experience';
    }
    return profession.isEmpty ? 'مهني' : profession;
  }

  bool _matchesFilter(Map<String, dynamic> profile) {
    final address = MerchantProfileFields.addressFromMap(profile).toLowerCase();
    switch (_filter) {
      case _ProfessionalsFilter.all:
        return true;
      case _ProfessionalsFilter.available:
        return MerchantProfileFields.isAcceptingCustomerCalls(profile);
      case _ProfessionalsFilter.baghdad:
        return address.contains('بغداد') || address.contains('baghdad');
      case _ProfessionalsFilter.nearby:
        return MerchantProfileFields.hasMapLocation(profile) ||
            address.trim().isNotEmpty;
    }
  }

  bool _matchesSearch(Map<String, dynamic> profile, String query) {
    if (query.isEmpty) return true;
    final name = _profileName(profile).toLowerCase();
    final desc = _profileDescription(profile).toLowerCase();
    final phone = _profilePhone(profile).toLowerCase();
    final whatsapp = _profileWhatsapp(profile).toLowerCase();
    final address =
        MerchantProfileFields.addressFromMap(profile).toLowerCase();
    return name.contains(query) ||
        desc.contains(query) ||
        phone.contains(query) ||
        whatsapp.contains(query) ||
        address.contains(query);
  }

  List<Map<String, dynamic>> _applyFilters(List<Map<String, dynamic>> profiles) {
    final query = _searchController.text.trim().toLowerCase();
    return profiles
        .where((p) => _matchesFilter(p) && _matchesSearch(p, query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: SizedBox(
                  height: 52,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 52),
                        child: Text(
                          widget.profession.titleAr,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const ShopBackButton(onPrimary: true),
                          const Spacer(),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => setState(() {
                                _searchOpen = !_searchOpen;
                                if (!_searchOpen) {
                                  _searchController.clear();
                                }
                              }),
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(
                                  _searchOpen
                                      ? CupertinoIcons.xmark
                                      : CupertinoIcons.search,
                                  color: AppColors.accent,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _reload,
                              borderRadius: BorderRadius.circular(16),
                              child: const SizedBox(
                                width: 40,
                                height: 48,
                                child: Icon(
                                  CupertinoIcons.refresh,
                                  color: AppColors.accent,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'ابحث في ${widget.profession.titleAr}',
                  hintStyle: const TextStyle(
                    fontFamily: 'Cairo',
                    color: Color(0xFF9CA3AF),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  prefixIcon: const Icon(
                    CupertinoIcons.search,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.primary),
                  ),
                ),
              ),
            ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _futureProfiles,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                if (snapshot.hasError) {
                  return _EmptyState(
                    message:
                        'تعذر تحميل بيانات ${widget.profession.titleAr}',
                  );
                }

                final profiles = snapshot.data ?? const [];
                final filtered = _applyFilters(profiles);
                final query = _searchController.text.trim();

                return Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(14, 12, 14, 0),
                      child: _ProfessionalDisclaimer(),
                    ),
                    SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                        children: [
                          _filterChip('الكل', _ProfessionalsFilter.all),
                          _filterChip(
                            'متاح الآن',
                            _ProfessionalsFilter.available,
                          ),
                          _filterChip('بغداد', _ProfessionalsFilter.baghdad),
                          _filterChip('قربك', _ProfessionalsFilter.nearby),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? _EmptyState(
                              message: query.isEmpty &&
                                      _filter == _ProfessionalsFilter.all
                                  ? 'لا يوجد مزودو خدمة في ${widget.profession.titleAr} بعد'
                                  : 'لا توجد نتائج مطابقة',
                            )
                          : RefreshIndicator(
                              onRefresh: () async {
                                final next = _loadProfiles();
                                setState(() => _futureProfiles = next);
                                await next;
                              },
                              child: ListView.builder(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  4,
                                  14,
                                  24,
                                ),
                                itemCount: filtered.length,
                                itemBuilder: (context, index) {
                                  final profile = filtered[index];
                                  return _ProfessionalCard(
                                    profile: profile,
                                    name: _profileName(profile),
                                    typeLine: _typeLine(profile),
                                    description:
                                        _profileDescription(profile),
                                    phone: _profilePhone(profile),
                                    whatsapp: _profileWhatsapp(profile),
                                    address:
                                        MerchantProfileFields.addressFromMap(
                                      profile,
                                    ),
                                    profileImageBase64: profile[
                                            'profile_image_base64']
                                        ?.toString(),
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, _ProfessionalsFilter value) {
    final selected = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.primary,
            width: selected ? 1 : 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: selected ? Colors.white : AppColors.primary,
          ),
        ),
      ),
    );
  }
}

class _ProfessionalDisclaimer extends StatelessWidget {
  const _ProfessionalDisclaimer();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: const Text(
        'التطبيق وسيط للتواصل فقط — الاتفاق والدفع مباشرة مع المهني عبر واتساب، بدون عمولة.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          height: 1.45,
          color: Color(0xFF8A5A00),
        ),
      ),
    );
  }
}

void _openImageFullscreen(
  BuildContext context,
  String imageBase64,
) {
  Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: '',
      pageBuilder: (context, _, __) => Scaffold(
        backgroundColor: Colors.black.withValues(alpha: 0.92),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.white, size: 26),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: Center(
          child: InteractiveViewer(
            maxScale: 5,
            minScale: 1,
            child: AppImage(
              imageData: imageBase64,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    ),
  );
}

class _ProfessionalCard extends StatelessWidget {
  final Map<String, dynamic> profile;
  final String name;
  final String typeLine;
  final String description;
  final String phone;
  final String whatsapp;
  final String address;
  final String? profileImageBase64;

  const _ProfessionalCard({
    required this.profile,
    required this.name,
    required this.typeLine,
    required this.description,
    required this.phone,
    required this.whatsapp,
    required this.address,
    required this.profileImageBase64,
  });

  Future<void> _openWhatsApp() async {
    final target = whatsapp.trim().isNotEmpty ? whatsapp.trim() : phone.trim();
    if (target.isEmpty) return;
    await AppHelpers.launchWhatsApp(target, 'مرحباً $name');
  }

  @override
  Widget build(BuildContext context) {
    final hours = MerchantProfileFields.workingHoursLabel(profile);
    final isAvailable =
        MerchantProfileFields.isAcceptingCustomerCalls(profile);
    final canWhatsApp =
        whatsapp.trim().isNotEmpty || phone.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x10000000),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: AppColors.textPrimary,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      typeLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF7A8A8D),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: Color(0xFF5A6B6E),
                      ),
                    ),
                    if (address.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 15,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              address,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF5A6B6E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (hours != 'غير محدد') ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 15,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'الدوام: $hours',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF5A6B6E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: (profileImageBase64 ?? '').isNotEmpty
                    ? () => _openImageFullscreen(
                          context,
                          profileImageBase64 ?? '',
                        )
                    : null,
                child: SizedBox(
                  width: 92,
                  height: 92,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: ColoredBox(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          child: AppImage(
                            imageData: profileImageBase64,
                            width: 92,
                            height: 92,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      if (isAvailable)
                        Positioned(
                          left: 6,
                          right: 6,
                          bottom: 6,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Text(
                                'متاح',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.1,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!canWhatsApp)
            const Text(
              'لا يتوفر تواصل مع مزوّد الخدمة حالياً.',
              style: TextStyle(
                fontFamily: 'Cairo',
                color: Colors.grey,
                fontSize: 12,
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _openWhatsApp,
                icon: const WhatsAppIcon(size: 16),
                label: const Text(
                  'واتساب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String message;

  const _EmptyState({
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.engineering_outlined,
              size: 48,
              color: Colors.grey,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
