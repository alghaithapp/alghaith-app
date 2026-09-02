import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

/// أنيميشن انتظار السيارة (dotLottie) أثناء البحث عن كابتن.
class TaxiWaitingCarLottie extends StatelessWidget {
  const TaxiWaitingCarLottie({
    super.key,
    this.size = 220,
  });

  final double size;

  static const assetPath = 'assets/lottie/man_waiting_car.lottie';

  /// فك ضغط ملفات `.lottie` (ZIP + animations/*.json).
  static Future<LottieComposition?> decodeDotLottie(List<int> bytes) {
    return LottieComposition.decodeZip(
      bytes,
      filePicker: (files) {
        String normalize(String name) =>
            name.replaceAll(r'\', '/').toLowerCase();

        for (final file in files) {
          final name = normalize(file.name);
          if (name.startsWith('animations/') && name.endsWith('.json')) {
            return file;
          }
        }
        for (final file in files) {
          final name = normalize(file.name);
          if (name.endsWith('.json') && !name.endsWith('manifest.json')) {
            return file;
          }
        }
        for (final file in files) {
          if (normalize(file.name).endsWith('.json')) return file;
        }
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Lottie.asset(
        assetPath,
        decoder: decodeDotLottie,
        fit: BoxFit.contain,
        repeat: true,
        errorBuilder: (context, error, stackTrace) {
          return Icon(
            Icons.directions_car_filled_rounded,
            size: size * 0.35,
            color: Colors.white.withValues(alpha: 0.85),
          );
        },
      ),
    );
  }
}
