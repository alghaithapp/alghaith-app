import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_update_service.dart';

class AppUpdateChecker {
  AppUpdateChecker._();

  static const _dismissPrefix = 'update_prompt_dismissed_';

  static Future<bool> shouldShowOptionalPrompt(AppUpdateCheckResult result) async {
    if (!result.requiresUpdate || result.isForceUpdate) return false;
    final label = result.availableVersionLabel?.trim() ?? '';
    if (label.isEmpty) return true;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_dismissPrefix$label') != true;
  }

  static Future<void> markOptionalPromptDismissed(AppUpdateCheckResult result) async {
    final label = result.availableVersionLabel?.trim() ?? '';
    if (label.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_dismissPrefix$label', true);
  }

  static Future<void> checkAndPrompt(BuildContext context) async {
    if (!context.mounted) return;

    showCupertinoDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => const PopScope(
        canPop: false,
        child: Center(child: CupertinoActivityIndicator(radius: 16)),
      ),
    );

    final result = await AppUpdateService.evaluateForManualCheck();

    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();

    if (result.status == AppUpdateCheckStatus.checkFailed) {
      await _showCheckFailed(context, result);
      return;
    }

    if (result.requiresUpdate) {
      await promptOptionalUpdate(context, result);
      return;
    }

    await _showUpToDate(context, result);
  }

  static Future<void> promptOptionalUpdate(
    BuildContext context,
    AppUpdateCheckResult result,
  ) async {
    final policy = result.policy;
    final message = result.isForceUpdate
        ? (policy?.messageAr.trim().isNotEmpty == true
            ? policy!.messageAr
            : 'يجب تحديث التطبيق للمتابعة.')
        : (policy?.optionalUpdateMessageAr.trim().isNotEmpty == true
            ? policy!.optionalUpdateMessageAr
            : 'يتوفر إصدار أحدث من التطبيق في المتجر.');
    final latestVersion = result.availableVersionLabel?.trim() ?? '';
    final storeUrl = result.storeUrl?.trim() ?? '';

    if (storeUrl.isEmpty) {
      if (!context.mounted) return;
      await showCupertinoDialog<void>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(
            result.isForceUpdate ? 'تحديث مطلوب' : 'تحديث متوفر',
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
          ),
          content: Text(
            latestVersion.isNotEmpty
                ? '$message\n\nالإصدار في المتجر: $latestVersion'
                : '$message\n\nتعذر فتح رابط المتجر حالياً.',
            style: const TextStyle(fontFamily: 'Cairo', height: 1.5),
          ),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('حسناً', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      );
      return;
    }

    if (!context.mounted) return;
    final goToStore = await showCupertinoDialog<bool>(
      context: context,
      barrierDismissible: !result.isForceUpdate,
      builder: (dialogContext) => PopScope(
        canPop: !result.isForceUpdate,
        child: CupertinoAlertDialog(
          title: Text(
            result.isForceUpdate ? 'تحديث مطلوب' : 'تحديث متوفر',
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
          ),
          content: Text(
            latestVersion.isNotEmpty
                ? '$message\n\nالإصدار في المتجر: $latestVersion\nإصدارك: ${result.currentVersionName} (${result.currentBuildNumber})'
                : message,
            style: const TextStyle(fontFamily: 'Cairo', height: 1.5),
          ),
          actions: [
            if (!result.isForceUpdate)
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('لاحقاً', style: TextStyle(fontFamily: 'Cairo')),
              ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                'الذهاب للمتجر',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (goToStore == true) {
      await _openStore(storeUrl);
    } else if (!result.isForceUpdate) {
      await markOptionalPromptDismissed(result);
    }
  }

  static Future<void> _showUpToDate(
    BuildContext context,
    AppUpdateCheckResult result,
  ) async {
    if (!context.mounted) return;
    await showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text(
          'لا يوجد تحديث',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: Text(
          'أنت تستخدم أحدث إصدار متاح في المتجر.\n'
          'الإصدار الحالي: ${result.currentVersionName} (${result.currentBuildNumber})',
          style: const TextStyle(fontFamily: 'Cairo', height: 1.5),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('حسناً', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
  }

  static Future<void> _showCheckFailed(
    BuildContext context,
    AppUpdateCheckResult result,
  ) async {
    if (!context.mounted) return;
    await showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text(
          'تعذر التحقق',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: Text(
          'لم نتمكن من الاتصال بالمتجر أو الخادم الآن.\n'
          'الإصدار الحالي: ${result.currentVersionName} (${result.currentBuildNumber})\n'
          'حاول مرة أخرى لاحقاً أو افتح المتجر يدوياً.',
          style: const TextStyle(fontFamily: 'Cairo', height: 1.5),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('حسناً', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
  }

  static Future<void> _openStore(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
