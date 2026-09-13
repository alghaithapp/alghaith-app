import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/merchant_models.dart';
import '../../../providers/app_provider.dart';
import '../providers/merchant_provider_context.dart';
import '../services/merchant_service.dart';

class MerchantOffersScreen extends StatelessWidget {
  const MerchantOffersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final labels = merchant.merchantLabels;
    final offers = merchant.merchantOffers;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F4F6),
      appBar: AppBar(
        title: Text(
          'عروض ${labels.storeLabelAr}',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepOrange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => _showOfferDialog(context),
            icon: const Icon(Icons.add_rounded),
            label: Text(
              'إنشاء عرض جديد',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (offers.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  const Icon(Icons.local_offer_outlined,
                      size: 42, color: Colors.deepOrange),
                  const SizedBox(height: 10),
                  Text(
                    'لا توجد عروض بعد',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'أنشئ أول عرض أو خصم واختر المنتجات من قائمة متجرك.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            )
          else
            ...offers.map(
              (offer) => _OfferCard(
                offer: offer,
                onEdit: () => _showOfferDialog(context, offer: offer),
                onToggle: () => context
                    .merchantProvider
                    .toggleMerchantOfferActive(offer.id),
                onDelete: () => _confirmDelete(context, offer),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showOfferDialog(
    BuildContext context, {
    MerchantOffer? offer,
  }) async {
    final merchant = context.merchantProvider;
    final isEdit = offer != null;
    final availableProducts = merchant.merchantItems;

    final formKey = GlobalKey<FormState>();
    final titleArController = TextEditingController(text: offer?.titleAr ?? '');
    final titleEnController = TextEditingController(text: offer?.titleEn ?? '');
    final discountController =
        TextEditingController(text: offer?.discountPercent.toString() ?? '');
    final selectedProducts = <String>{...?offer?.productNamesAr};

    DateTime startDate = _parseDate(offer?.startDate) ?? DateTime.now();
    final existingEnd = _parseDate(offer?.endDate);
    final initialDurationDays = existingEnd != null
        ? (existingEnd
                    .difference(DateTime(
                        startDate.year, startDate.month, startDate.day))
                    .inDays +
                1)
            .clamp(1, 365)
        : 7;
    final durationController =
        TextEditingController(text: initialDurationDays.toString());
    bool isActive = offer?.isActive ?? true;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            int parseDurationDays() {
              final parsed = int.tryParse(durationController.text.trim());
              if (parsed == null || parsed < 1) return 7;
              return parsed.clamp(1, 365);
            }

            DateTime computedEndDate() {
              final days = parseDurationDays();
              return DateTime(startDate.year, startDate.month, startDate.day)
                  .add(Duration(days: days - 1));
            }

            Future<void> pickStartDate() async {
              final picked = await showDatePicker(
                context: context,
                initialDate: startDate,
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: DateTime(2100),
              );
              if (picked != null) {
                setDialogState(() {
                  startDate = picked;
                });
              }
            }

            return AlertDialog(
              title: Text(
                isEdit
                    ? 'تعديل العرض'
                    : 'إنشاء عرض جديد',
                style: const TextStyle(fontFamily: 'Cairo'),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: titleArController,
                        decoration: InputDecoration(
                          labelText: 'عنوان العرض',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'اكتب عنوان العرض';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: titleEnController,
                        decoration: const InputDecoration(
                          labelText: 'العنوان (اختياري)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: discountController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText:
                              'نسبة الخصم',
                          suffixText: '%',
                        ),
                        validator: (value) {
                          final parsed = int.tryParse((value ?? '').trim());
                          if (parsed == null || parsed <= 0 || parsed > 100) {
                            return 'أدخل نسبة صحيحة بين 1 و100';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: durationController,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'مدة ظهور العرض (بالأيام)',
                          helperText:
                              'بعد انتهاء الأيام يختفي العرض تلقائياً من الزبائن',
                          suffixText: 'يوم',
                        ),
                        validator: (value) {
                          final parsed = int.tryParse((value ?? '').trim());
                          if (parsed == null || parsed < 1 || parsed > 365) {
                            return 'أدخل عدد أيام بين 1 و365';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'سيظهر من ${_formatDate(startDate)} حتى ${_formatDate(computedEndDate())}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          color: Colors.grey,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'اختر من قائمة المنتجات',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (availableProducts.isEmpty)
                        Text(
                          'لا توجد منتجات بعد. أضف منتجات أولًا ثم أنشئ العرض.',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            color: Colors.grey,
                          ),
                        )
                      else
                        ...availableProducts.map(
                          (product) => CheckboxListTile(
                            value: selectedProducts.contains(product.nameAr),
                            onChanged: (selected) {
                              setDialogState(() {
                                if (selected == true) {
                                  selectedProducts.add(product.nameAr);
                                } else {
                                  selectedProducts.remove(product.nameAr);
                                }
                              });
                            },
                            title: Text(
                              product.nameAr,
                              style: const TextStyle(fontFamily: 'Cairo'),
                            ),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        value: isActive,
                        onChanged: (value) =>
                            setDialogState(() => isActive = value),
                        title: Text(
                          'العرض فعال',
                          style: const TextStyle(fontFamily: 'Cairo'),
                        ),
                        contentPadding: EdgeInsets.zero,
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: pickStartDate,
                        icon: const Icon(Icons.calendar_today_rounded),
                        label: Text(
                          'تاريخ البداية: ${_formatDate(startDate)}',
                          style: const TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: isSaving ? null : () async {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    if (selectedProducts.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'اختر منتجًا واحدًا على الأقل',
                          ),
                        ),
                      );
                      return;
                    }

                    final parsedDiscount =
                        int.parse(discountController.text.trim());
                    final endDate = computedEndDate();
                    final payload = MerchantOffer(
                      id: offer?.id ??
                          DateTime.now().millisecondsSinceEpoch.toString(),
                      titleAr: titleArController.text.trim(),
                      titleEn: titleEnController.text.trim(),
                      discountPercent: parsedDiscount,
                      startDate: _formatDate(startDate),
                      endDate: _formatDate(endDate),
                      productNamesAr: selectedProducts.toList(),
                      isActive: isActive,
                    );

                    setDialogState(() => isSaving = true);
                    try {
                      if (isEdit) {
                        await merchant.updateMerchantOffer(payload);
                      } else {
                        await merchant.addMerchantOffer(payload);
                      }
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                    } catch (error) {
                      if (!dialogContext.mounted) return;
                      setDialogState(() => isSaving = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'تعذر حفظ العرض: $error',
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      );
                    }
                  },
                  child: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('حفظ'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    MerchantOffer offer,
  ) async {
    final merchant = context.merchantProvider;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'حذف العرض',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        content: Text(
          'هل تريد حذف هذا العرض نهائيًا؟',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (result == true) {
      try {
        await merchant.deleteMerchantOffer(offer.id);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل حذف العرض: $e', style: const TextStyle(fontFamily: 'Cairo'))),
        );
      }
    }
  }

  static DateTime? _parseDate(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return DateTime.tryParse(value.replaceAll('/', '-'));
  }

  static String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}

class _OfferCard extends StatelessWidget {
  final MerchantOffer offer;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _OfferCard({
    required this.offer,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  offer.titleAr,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
              Switch(
                value: offer.isActive,
                onChanged: (_) => onToggle(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'خصم ${offer.discountPercent}%',
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'مدة ${offer.durationDays} يوم · من ${offer.startDate} إلى ${offer.endDate}',
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: Colors.grey,
            ),
          ),
          if (offer.productNamesAr.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: offer.productNamesAr
                  .map(
                    (name) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F7),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        name,
                        style: const TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: Text(
                  'تعديل',
                  style: const TextStyle(fontFamily: 'Cairo'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
                label: Text(
                  'حذف',
                  style: const TextStyle(fontFamily: 'Cairo'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
