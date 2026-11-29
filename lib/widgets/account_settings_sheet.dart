import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/user_role.dart';
import '../models/blocked_user.dart';
import '../services/app_controller.dart';
import '../services/app_links.dart';
import '../ui/responsive.dart';

Future<void> showAccountSettings(
  BuildContext context,
  AppController controller, {
  required Future<void> Function() onChangeIdentity,
}) async {
  final compact = context.isCompact;
  if (compact) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: .92,
        child: _AccountSettingsBody(
          controller: controller,
          onChangeIdentity: onChangeIdentity,
          close: () => Navigator.pop(sheetContext),
        ),
      ),
    );
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 560,
        height: 720,
        child: _AccountSettingsBody(
          controller: controller,
          onChangeIdentity: onChangeIdentity,
          close: () => Navigator.pop(dialogContext),
        ),
      ),
    ),
  );
}

class _AccountSettingsBody extends StatefulWidget {
  final AppController controller;
  final Future<void> Function() onChangeIdentity;
  final VoidCallback close;

  const _AccountSettingsBody({
    required this.controller,
    required this.onChangeIdentity,
    required this.close,
  });

  @override
  State<_AccountSettingsBody> createState() => _AccountSettingsBodyState();
}

class _AccountSettingsBodyState extends State<_AccountSettingsBody> {
  bool _busy = false;

  Future<void> _launch(Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bağlantı açılamadı.')),
      );
    }
  }


  Future<void> _showBlockedUsers() async {
    setState(() => _busy = true);
    List<BlockedUser> blocked;
    try {
      blocked = await widget.controller.fetchBlockedUsers();
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    Widget content(BuildContext listContext, StateSetter setLocal) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 10),
            child: Row(
              children: [
                const Icon(Icons.block_outlined),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Engellenen kullanıcılar',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  tooltip: 'Kapat',
                  onPressed: () => Navigator.pop(listContext),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: blocked.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(
                      child: Text('Engellediğin kullanıcı yok.'),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: blocked.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = blocked[index];
                      return ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person_off_outlined)),
                        title: Text(
                          item.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: const Text('Bu kullanıcının videoları gizleniyor.'),
                        trailing: TextButton(
                          onPressed: () async {
                            try {
                              await widget.controller.unblockUser(item.userId);
                              blocked.removeAt(index);
                              setLocal(() {});
                            } catch (error) {
                              if (!listContext.mounted) return;
                              ScaffoldMessenger.of(listContext).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    error.toString().replaceFirst('Exception: ', ''),
                                  ),
                                ),
                              );
                            }
                          },
                          child: const Text('Engeli kaldır'),
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    }

    if (context.isCompact) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (listContext) => StatefulBuilder(
          builder: (context, setLocal) => FractionallySizedBox(
            heightFactor: .72,
            child: content(listContext, setLocal),
          ),
        ),
      );
    } else {
      await showDialog<void>(
        context: context,
        builder: (listContext) => StatefulBuilder(
          builder: (context, setLocal) => Dialog(
            child: SizedBox(
              width: 520,
              height: 520,
              child: content(listContext, setLocal),
            ),
          ),
        ),
      );
    }
  }

  Future<void> _deleteAccount() async {
    final first = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hesabı kalıcı olarak sil?'),
        content: const Text(
          'Hesabın ve hesabına bağlı kişisel veriler silinecek. Maç geçmişindeki takım sonucu gibi ortak kayıtlar istatistik bütünlüğü için anonimleştirilmiş olarak kalabilir. Bu işlem geri alınamaz.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Devam Et'),
          ),
        ],
      ),
    );
    if (first != true || !mounted) return;

    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Son onay'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Silme işlemini onaylamak için aşağıya SİL yaz.'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'SİL'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              controller.text.trim().toUpperCase() == 'SİL',
            ),
            child: const Text('Hesabı Sil'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.controller.deleteMyAccount();
      if (!mounted) return;
      widget.close();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hesabın silindi.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final player = widget.controller.selectedPlayer;
    final role = widget.controller.currentRole;
    final authenticated = widget.controller.isAuthenticated;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Hesap ve Ayarlar'),
        actions: [
          IconButton(
            onPressed: widget.close,
            tooltip: 'Kapat',
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [scheme.primaryContainer, scheme.surfaceContainerHighest],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    child: Text(
                      player?.name.isNotEmpty == true
                          ? player!.name[0].toUpperCase()
                          : '?',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player?.name ?? (authenticated ? 'Hesap bağlı değil' : 'Misafir'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.controller.signedInEmail ?? 'Giriş yapılmadı',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (role != null) ...[
                          const SizedBox(height: 7),
                          Chip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(Icons.verified_user_outlined, size: 16),
                            label: Text(role.label),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _SectionTitle('Hesap'),
            _SettingsTile(
              icon: authenticated ? Icons.manage_accounts_outlined : Icons.login,
              title: authenticated ? 'Oyuncu / hesap seçimini değiştir' : 'Giriş yap veya hesap oluştur',
              subtitle: authenticated
                  ? 'Bağlı oyuncu profilini veya oturumunu yönet.'
                  : 'Kişiselleştirilmiş istatistik ve katılım için giriş yap.',
              onTap: _busy
                  ? null
                  : () async {
                      widget.close();
                      await widget.onChangeIdentity();
                    },
            ),
            if (authenticated)
              _SettingsTile(
                icon: Icons.logout,
                title: 'Çıkış yap',
                onTap: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        await widget.controller.signOut();
                        if (!mounted) return;
                        widget.close();
                      },
              ),
            const SizedBox(height: 12),
            _SectionTitle('Görünüm'),
            SwitchListTile.adaptive(
              secondary: Icon(widget.controller.darkMode ? Icons.dark_mode_outlined : Icons.light_mode_outlined),
              title: const Text('Koyu tema', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('Tema tercihin bu cihazda saklanır.'),
              value: widget.controller.darkMode,
              onChanged: (value) => widget.controller.setDarkMode(value),
            ),
            const SizedBox(height: 12),
            _SectionTitle('Gizlilik ve destek'),
            _SettingsTile(
              icon: Icons.privacy_tip_outlined,
              title: 'Gizlilik Politikası',
              subtitle: 'Toplanan veriler, saklama ve silme politikası.',
              onTap: () => _launch(AppLinks.privacy),
            ),
            _SettingsTile(
              icon: Icons.description_outlined,
              title: 'Kullanım Koşulları',
              subtitle: 'Gol videosu ve topluluk içeriği kuralları dahil.',
              onTap: () => _launch(AppLinks.terms),
            ),
            _SettingsTile(
              icon: Icons.support_agent_outlined,
              title: 'Destek',
              subtitle: 'Sorun, içerik bildirimi veya hesap desteği.',
              onTap: () => _launch(AppLinks.supportEmail),
            ),
            if (authenticated)
              _SettingsTile(
                icon: Icons.block_outlined,
                title: 'Engellenen kullanıcılar',
                subtitle: 'Engellediğin video yükleyicilerini yönet.',
                onTap: _busy ? null : _showBlockedUsers,
              ),
            if (authenticated) ...[
              const SizedBox(height: 12),
              _SectionTitle('Hesap silme'),
              _SettingsTile(
                icon: Icons.delete_forever_outlined,
                title: 'Hesabımı kalıcı olarak sil',
                subtitle: 'Uygulama hesabını ve kişisel verilerini silme isteğini hemen başlatır.',
                destructive: true,
                onTap: _busy ? null : _deleteAccount,
              ),
              _SettingsTile(
                icon: Icons.open_in_new,
                title: 'Web üzerinden hesap silme bilgisi',
                onTap: () => _launch(AppLinks.accountDeletion),
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;

  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? scheme.error : null;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      minLeadingWidth: 36,
      leading: Icon(icon, color: color),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w800, color: color),
      ),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
