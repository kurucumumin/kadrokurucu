import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/player.dart';
import '../models/user_role.dart';
import '../services/app_controller.dart';
import '../services/app_links.dart';
import '../services/auth_validation.dart';

Future<void> showIdentityChooserDialog(
  BuildContext context,
  AppController controller, {
  bool allowCancel = false,
}) async {
  final isMobile = MediaQuery.sizeOf(context).width < 700;

  if (isMobile) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: allowCancel,
      enableDrag: allowCancel,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.52),
      builder: (sheetContext) => IdentityChooserDialog(
        controller: controller,
        allowCancel: allowCancel,
        mobileSheet: true,
      ),
    );
    return;
  }

  await showDialog<void>(
    context: context,
    barrierDismissible: allowCancel,
    builder: (dialogContext) => IdentityChooserDialog(
      controller: controller,
      allowCancel: allowCancel,
    ),
  );
}

class IdentityChooserDialog extends StatefulWidget {
  final AppController controller;
  final bool allowCancel;
  final bool mobileSheet;

  const IdentityChooserDialog({
    super.key,
    required this.controller,
    required this.allowCancel,
    this.mobileSheet = false,
  });

  @override
  State<IdentityChooserDialog> createState() => _IdentityChooserDialogState();
}

class _IdentityChooserDialogState extends State<IdentityChooserDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _inviteController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  int? _selectedPlayerId;
  bool _registerMode = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _busy = false;
  String? _message;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedPlayerId = widget.controller.appUser?.playerId;
    _emailController.text = widget.controller.signedInEmail ?? '';
    _inviteController.text = Uri.base.queryParameters['invite']?.trim() ?? '';
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _inviteController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  String _friendlyAuthError(Object error) {
    final raw = error.toString();
    final lower = raw.toLowerCase();

    if (lower.contains('invalid login credentials') ||
        lower.contains('invalid_credentials')) {
      return 'E-posta veya şifre hatalı.';
    }
    if (lower.contains('email not confirmed') ||
        lower.contains('email_not_confirmed')) {
      return 'E-posta doğrulaması açık. Mail kullanmadan kayıt/giriş için Supabase Authentication > Providers > Email içinden Confirm email seçeneğini kapat.';
    }
    if (lower.contains('user already registered') ||
        lower.contains('user_already_exists') ||
        lower.contains('already been registered')) {
      return 'Bu e-posta ile daha önce hesap oluşturulmuş. Giriş Yap sekmesini kullan.';
    }
    if (lower.contains('weak_password') ||
        lower.contains('password should be') ||
        lower.contains('password is too short')) {
      return 'Şifre yeterince güçlü değil. En az 8 karakter kullan.';
    }
    if (lower.contains('signup is disabled') ||
        lower.contains('signup_disabled')) {
      return 'Yeni kullanıcı kaydı Supabase tarafında kapalı. Authentication > Providers > Email ayarını kontrol et.';
    }
    if (lower.contains('rate limit') || lower.contains('too many requests')) {
      return 'Çok fazla giriş denemesi yapıldı. Kısa bir süre bekleyip tekrar dene.';
    }
    if (lower.contains('network') || lower.contains('failed to fetch')) {
      return 'Sunucuya ulaşılamadı. İnternet bağlantını kontrol edip tekrar dene.';
    }
    return raw.replaceFirst('Exception: ', '');
  }

  String? _validateCredentials({required bool registering}) {
    if (registering) {
      return AuthInputValidator.validateRegistration(
        email: _emailController.text,
        password: _passwordController.text,
        confirmation: _confirmPasswordController.text,
      );
    }
    return AuthInputValidator.validateLogin(
      email: _emailController.text,
      password: _passwordController.text,
    );
  }

  void _continueAsGuest() {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.controller.chooseGuest();
    Navigator.of(context).pop();
  }

  Future<void> _signIn() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final validation = _validateCredentials(registering: false);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });

    try {
      await widget.controller.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return;
      _selectedPlayerId = widget.controller.appUser?.playerId;
      setState(() {
        _message = widget.controller.appUser?.playerId == null
            ? 'Giriş başarılı. Şimdi kendi oyuncu profilini bir kez bağla.'
            : 'Giriş başarılı.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyAuthError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final validation = _validateCredentials(registering: true);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });

    try {
      final signedIn = await widget.controller.registerWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return;

      if (!signedIn) {
        setState(() {
          _message = null;
          _error = 'Kayıt tamamlandı ancak oturum başlatılmadı. '
              'Mail bağımsız kayıt için Supabase Authentication > Providers > Email > Confirm email seçeneği kapalı olmalı. '
              'Bu e-posta daha önce Magic Link testiyle oluşturulduysa Authentication > Users içindeki eski test hesabını silip yeniden kayıt ol.';
        });
        return;
      }

      _selectedPlayerId = widget.controller.appUser?.playerId;
      setState(() {
        _message = 'Hesabın oluşturuldu ve giriş yapıldı. Şimdi kendi oyuncu profilini bir kez bağla.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyAuthError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }


  Future<void> _redeemInvite() async {
    final code = _inviteController.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _error = 'Davet kodunu gir.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.controller.redeemPlayerInvite(code);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyAuthError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _claimPlayer() async {
    final id = _selectedPlayerId;
    if (id == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.controller.claimPlayerProfile(id);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyAuthError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      await widget.controller.signOut();
      if (!mounted) return;
      _passwordController.clear();
      _confirmPasswordController.clear();
      _selectedPlayerId = null;
      setState(() {
        _busy = false;
        _message = 'Çıkış yapıldı.';
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _friendlyAuthError(error);
      });
    }
  }

  void _changeMode(bool registerMode) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _registerMode = registerMode;
      _error = null;
      _message = null;
      _confirmPasswordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final current = controller.appUser;
    final claimablePlayers = controller.players
        .where(
          (player) =>
              player.authUserId == null || player.authUserId == current?.userId,
        )
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final body = _buildBody(
      context,
      controller: controller,
      current: current,
      claimablePlayers: claimablePlayers,
      mobile: widget.mobileSheet,
    );

    return PopScope(
      canPop: widget.allowCancel,
      child: widget.mobileSheet
          ? _buildMobileSheet(context, body)
          : _buildDesktopDialog(context, body),
    );
  }

  Widget _buildMobileSheet(BuildContext context, Widget body) {
    final media = MediaQuery.of(context);
    final scheme = Theme.of(context).colorScheme;
    final availableHeight = math.max(
      320.0,
      media.size.height - media.viewInsets.bottom - media.padding.top - 8,
    );

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: scheme.surface,
          elevation: 18,
          clipBehavior: Clip.antiAlias,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.min(availableHeight, media.size.height * .94),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 9),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                _Header(
                  compact: true,
                  allowClose: widget.allowCancel,
                  onClose: _busy ? null : () => Navigator.of(context).pop(),
                ),
                Divider(height: 1, color: scheme.outlineVariant),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: body,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopDialog(BuildContext context, Widget body) {
    final media = MediaQuery.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 600,
          maxHeight: math.min(780, media.size.height - 48),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Header(
              compact: false,
              allowClose: widget.allowCancel,
              onClose: _busy ? null : () => Navigator.of(context).pop(),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required AppController controller,
    required AppUser? current,
    required List<Player> claimablePlayers,
    required bool mobile,
  }) {
    final scheme = Theme.of(context).colorScheme;

    return AutofillGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (current == null) ...[
            _AuthModeSwitch(
              registerMode: _registerMode,
              enabled: !_busy,
              onChanged: _changeMode,
            ),
            const SizedBox(height: 16),
            Text(
              _registerMode ? 'Yeni hesap oluştur' : 'Hesabına giriş yap',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              _registerMode
                  ? 'Bir kez kayıt ol; daha sonra e-posta ve şifrenle hızlıca giriş yap.'
                  : 'Kayıt olurken kullandığın e-posta ve şifreni gir.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _emailController,
              focusNode: _emailFocus,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _passwordFocus.requestFocus(),
              decoration: const InputDecoration(
                labelText: 'E-posta',
                hintText: 'ornek@mail.com',
                prefixIcon: Icon(Icons.alternate_email),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              focusNode: _passwordFocus,
              enabled: !_busy,
              obscureText: _obscurePassword,
              textInputAction: _registerMode
                  ? TextInputAction.next
                  : TextInputAction.done,
              autofillHints: [
                _registerMode
                    ? AutofillHints.newPassword
                    : AutofillHints.password,
              ],
              onSubmitted: (_) {
                if (_busy) return;
                if (_registerMode) {
                  _confirmPasswordFocus.requestFocus();
                } else {
                  _signIn();
                }
              },
              decoration: InputDecoration(
                labelText: 'Şifre',
                helperText: _registerMode ? 'En az 8 karakter' : null,
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'Şifreyi göster'
                      : 'Şifreyi gizle',
                  onPressed: _busy
                      ? null
                      : () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            if (_registerMode) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _confirmPasswordController,
                focusNode: _confirmPasswordFocus,
                enabled: !_busy,
                obscureText: _obscureConfirmPassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) {
                  if (!_busy) _register();
                },
                decoration: InputDecoration(
                  labelText: 'Şifre tekrar',
                  prefixIcon: const Icon(Icons.lock_reset_outlined),
                  suffixIcon: IconButton(
                    tooltip: _obscureConfirmPassword
                        ? 'Şifreyi göster'
                        : 'Şifreyi gizle',
                    onPressed: _busy
                        ? null
                        : () => setState(
                              () => _obscureConfirmPassword =
                                  !_obscureConfirmPassword,
                            ),
                    icon: Icon(
                      _obscureConfirmPassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed:
                    _busy ? null : (_registerMode ? _register : _signIn),
                icon: Icon(
                  _registerMode ? Icons.person_add_alt_1 : Icons.login,
                ),
                label: Text(
                  _registerMode ? 'Hesap oluştur' : 'Giriş yap',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: Divider(color: scheme.outlineVariant)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'veya',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ),
                Expanded(child: Divider(color: scheme.outlineVariant)),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _continueAsGuest,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text(
                  'Misafir olarak devam et',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Misafir modunda oyuncuları, maçları ve istatistikleri görebilirsin; değişiklik yapamazsın.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 2,
              runSpacing: 2,
              children: [
                TextButton(
                  onPressed: () => launchUrl(
                    AppLinks.privacy,
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Text('Gizlilik'),
                ),
                TextButton(
                  onPressed: () => launchUrl(
                    AppLinks.terms,
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Text('Koşullar'),
                ),
                TextButton(
                  onPressed: () => launchUrl(
                    AppLinks.accountDeletion,
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Text('Hesap silme'),
                ),
              ],
            ),
          ] else if (current.playerId == null) ...[
            _AccountInfoCard(
              icon: Icons.verified_user_outlined,
              title: 'Giriş başarılı',
              subtitle: current.email,
            ),
            const SizedBox(height: 14),
            Text(
              'Son bir adım',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Oyuncu havuzundan kendi profilini seç. Bunu yalnızca ilk girişte yapacaksın.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withOpacity(.28),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: scheme.primary.withOpacity(.18)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Davet kodun varsa',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _inviteController,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Davet kodu',
                      hintText: 'KADRO-AB12CD',
                      prefixIcon: Icon(Icons.vpn_key_outlined),
                    ),
                    onSubmitted: (_) {
                      if (!_busy) _redeemInvite();
                    },
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: _busy ? null : _redeemInvite,
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('Davetle profili bağla'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: Divider(color: scheme.outlineVariant)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('veya', style: TextStyle(color: scheme.onSurfaceVariant)),
                ),
                Expanded(child: Divider(color: scheme.outlineVariant)),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              value: _selectedPlayerId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Ben hangi oyuncuyum?',
                prefixIcon: Icon(Icons.person_search_outlined),
              ),
              items: claimablePlayers
                  .map(
                    (player) => DropdownMenuItem<int>(
                      value: player.id,
                      child: Text(player.name),
                    ),
                  )
                  .toList(),
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _selectedPlayerId = value),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed:
                    _busy || _selectedPlayerId == null ? null : _claimPlayer,
                icon: const Icon(Icons.link),
                label: const Text(
                  'Profili hesabıma bağla',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _busy ? null : _signOut,
              icon: const Icon(Icons.logout),
              label: const Text('Bu hesaptan çık'),
            ),
          ] else ...[
            Container(
              padding: EdgeInsets.all(mobile ? 16 : 20),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withOpacity(.42),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: scheme.primary.withOpacity(.25)),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    child: const Icon(Icons.person_outline, size: 28),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    controller.selectedPlayer?.name ?? current.email,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${current.role.label} • ${current.email}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed:
                          _busy ? null : () => Navigator.of(context).pop(),
                      child: const Text('Devam et'),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _signOut,
                    icon: const Icon(Icons.logout),
                    label: const Text('Çıkış yap'),
                  ),
                ],
              ),
            ),
          ],
          if (_message != null) ...[
            const SizedBox(height: 14),
            _StatusBanner(
              icon: Icons.check_circle_outline,
              message: _message!,
              color: scheme.primary,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            _StatusBanner(
              icon: Icons.error_outline,
              message: _error!,
              color: scheme.error,
            ),
          ],
          if (_busy) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final bool compact;
  final bool allowClose;
  final VoidCallback? onClose;

  const _Header({
    required this.compact,
    required this.allowClose,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 16 : 22,
        compact ? 10 : 20,
        compact ? 8 : 12,
        compact ? 12 : 18,
      ),
      child: Row(
        children: [
          Container(
            width: compact ? 42 : 48,
            height: compact ? 42 : 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1B5E20), Color(0xFF43A047)],
              ),
              borderRadius: BorderRadius.circular(compact ? 13 : 15),
            ),
            child: const Icon(Icons.sports_soccer, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'KadroKurucu hesabı',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (compact
                          ? Theme.of(context).textTheme.titleLarge
                          : Theme.of(context).textTheme.headlineSmall)
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 2),
                Text(
                  'Giriş yap, kayıt ol veya misafir devam et.',
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          if (allowClose)
            IconButton(
              tooltip: 'Kapat',
              onPressed: onClose,
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }
}

class _AuthModeSwitch extends StatelessWidget {
  final bool registerMode;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _AuthModeSwitch({
    required this.registerMode,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget option({
      required bool active,
      required String text,
      required IconData icon,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(13),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
            decoration: BoxDecoration(
              color: active ? scheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: active ? scheme.onPrimary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: active
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(.72),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          option(
            active: !registerMode,
            text: 'Giriş Yap',
            icon: Icons.login,
            onTap: () => onChanged(false),
          ),
          option(
            active: registerMode,
            text: 'Kayıt Ol',
            icon: Icons.person_add_alt_1,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final IconData icon;
  final String message;
  final Color color;

  const _StatusBanner({
    required this.icon,
    required this.message,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountInfoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _AccountInfoCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withOpacity(.38),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.primary.withOpacity(.22)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: scheme.primary.withOpacity(.12),
            foregroundColor: scheme.primary,
            child: Icon(icon),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
