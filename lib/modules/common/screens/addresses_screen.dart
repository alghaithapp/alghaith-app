import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import 'package:provider/provider.dart';
import '../../marketplace/providers/customer_checkout_context.dart';

class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final checkout = context.watchCheckoutProvider();

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: CupertinoNavigationBar(
        middle: Text("عناويني", style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          child: const Icon(CupertinoIcons.add_circled_solid, color: AppColors.accent),
          onPressed: () => _showAddAddressDialog(context),
        ),
      ),
      child: SafeArea(
        child: checkout.addresses.isEmpty
            ? Center(child: Text("لا توجد عناوين مضافة", style: const TextStyle(fontFamily: 'Cairo')))
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: checkout.addresses.length,
                itemBuilder: (context, index) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
                    child: Row(
                      children: [
                        const Icon(CupertinoIcons.location_solid, color: AppColors.accent),
                        const SizedBox(width: 15),
                        Expanded(child: Text(checkout.addresses[index], style: const TextStyle(fontFamily: 'Cairo'))),
                        CupertinoButton(
                          padding: EdgeInsets.zero,
                          child: const Icon(CupertinoIcons.delete, color: Colors.red, size: 20),
                          onPressed: () => checkout.removeAddress(index),
                        )
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }

  void _showAddAddressDialog(BuildContext context) {
    final controller = TextEditingController();
    final checkout = context.checkoutProvider;
    showCupertinoDialog(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text("إضافة عنوان جديد", style: TextStyle(fontFamily: 'Cairo')),
        content: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: CupertinoTextField(controller: controller, placeholder: 'مثال: الصويرة - حي السراي'),
        ),
        actions: [
          CupertinoDialogAction(child: const Text("إلغاء"), onPressed: () => Navigator.pop(context)),
          CupertinoDialogAction(
            child: const Text("إضافة"),
            onPressed: () {
              if (controller.text.isNotEmpty) {
                checkout.addAddress(controller.text);
              }
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}
