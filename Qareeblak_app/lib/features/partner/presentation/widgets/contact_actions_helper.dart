import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/partner_models.dart';

/// Copies [phone] to clipboard and shows an Arabic confirmation SnackBar.
Future<void> copyPhoneToClipboard(BuildContext context, String phone) async {
  final cleaned = phone.trim();
  if (cleaned.isEmpty) return;
  await Clipboard.setData(ClipboardData(text: cleaned));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('تم نسخ رقم الهاتف إلى الحافظة')),
  );
}

/// Launches the native phone dialer for [phone], with clipboard fallback if unavailable.
Future<void> launchCustomerCall(BuildContext context, String phone) async {
  final cleaned = phone.trim();
  if (cleaned.isEmpty) return;
  final uri = Uri(scheme: 'tel', path: cleaned);
  try {
    final ok = await launchUrl(uri);
    if (!ok && context.mounted) {
      await copyPhoneToClipboard(context, cleaned);
    }
  } catch (_) {
    if (context.mounted) {
      await copyPhoneToClipboard(context, cleaned);
    }
  }
}

/// Opens WhatsApp chat for [phone] normalized as Egyptian international format.
Future<void> launchCustomerWhatsApp(
  BuildContext context,
  String phone, {
  String? message,
}) async {
  final waNumber = formatEgyptWhatsAppNumber(phone);
  if (waNumber.isEmpty) return;
  final encodedMsg =
      message != null && message.trim().isNotEmpty
          ? '?text=${Uri.encodeComponent(message.trim())}'
          : '';
  final uri = Uri.parse('https://wa.me/$waNumber$encodedMsg');
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر فتح واتساب على هذا الجهاز، تم نسخ الرقم'),
        ),
      );
      await copyPhoneToClipboard(context, phone);
    }
  } catch (_) {
    if (context.mounted) {
      await copyPhoneToClipboard(context, phone);
    }
  }
}
