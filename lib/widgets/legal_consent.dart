import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_controller.dart';
import '../services/app_links.dart';

Future<bool> ensureUgcTermsAccepted(
  BuildContext context,
  AppController controller, {
  bool profilePhoto = false,
}) async {
  if (controller.ugcTermsAccepted) return true;

  var accepted = false;
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text(profilePhoto ? 'Profil fotoğrafı yükleme kuralları' : 'Gol videosu yükleme kuralları'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(profilePhoto ? 'Yalnızca paylaşmaya hakkın olan ve diğer kişilerin gizliliğini ihlal etmeyen fotoğrafları yükle. Profil fotoğrafını istediğin zaman kaldırabilirsin.' : 'Yalnızca paylaşmaya hakkın olan, maça ait ve diğer kişilerin gizliliğini ihlal etmeyen videoları yükle. Uygunsuz içerikler bildirilebilir ve kaldırılabilir.'),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: accepted,
                onChanged: (value) => setLocal(() => accepted = value ?? false),
                title: const Text(
                  'Kullanım Koşulları ve Gizlilik Politikası’nı kabul ediyorum.',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => launchUrl(
                      AppLinks.terms,
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Text('Koşullar'),
                  ),
                  TextButton(
                    onPressed: () => launchUrl(
                      AppLinks.privacy,
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Text('Gizlilik'),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: accepted ? () => Navigator.pop(dialogContext, true) : null,
            child: const Text('Kabul Et ve Devam Et'),
          ),
        ],
      ),
    ),
  );

  if (result == true) {
    await controller.acceptUgcTerms();
    return true;
  }
  return false;
}
