import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Alamat kebijakan privasi (juga diisi di Play Console → Konten aplikasi).
const kPrivacyPolicyUrl = 'https://sandypradana886.github.io/kasirpro-public/privacy.html';

Future<void> openPrivacyPolicy(BuildContext context) async {
  final ok = await launchUrl(Uri.parse(kPrivacyPolicyUrl), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tidak bisa membuka browser.')));
  }
}
