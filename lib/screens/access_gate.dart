import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/app_controller.dart';
import '../services/storage_service.dart';
import '../services/supabase_config.dart';
import '../services/supabase_repository.dart';
import '../widgets/identity_chooser_dialog.dart';
import '../widgets/member_presence.dart';
import 'community_lobby.dart';
import 'home_shell.dart';

/// The public route never instantiates a match repository or restores team data.
class AccessGate extends StatefulWidget {
  const AccessGate({super.key, required this.controller});
  final AppController controller;

  @override
  State<AccessGate> createState() => _AccessGateState();
}

class _AccessGateState extends State<AccessGate> {
  StreamSubscription<AuthState>? _auth;
  String? _account;
  bool _demo = false;
  CommunityChoice? _group;
  SupabaseRepository? get repository => widget.controller.remoteRepository;

  @override
  void initState() {
    super.initState();
    _account = repository?.currentUserId;
    _auth = repository?.authChanges.listen((event) {
      final id = event.session?.user.id;
      if (!mounted || id == _account) return;
      if (_account != null) Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() {
        _group = null;
        _account = id;
        _demo = false;
      });
    });
  }

  @override
  void dispose() {
    _auth?.cancel();
    super.dispose();
  }

  Future<void> _login() async {
    widget.controller.prepareIdentityChoice();
    await showIdentityChooserDialog(context, widget.controller,
        allowCancel: true);
    if (mounted &&
        _account == null &&
        widget.controller.identityChosenThisSession) {
      setState(() => _demo = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = _account;
    final group = _group;
    if (id == null) {
      return PublicPreview(
        demo: _demo,
        onLogin: repository == null ? null : _login,
        onToggle: () => setState(() => _demo = !_demo),
      );
    }
    if (group == null) {
      return CommunityLobby(
        key: ValueKey(id),
        repository: repository!,
        onSelected: (value) => setState(() => _group = value),
      );
    }
    return _CommunitySession(
      key: ValueKey('$id:${group.id}'),
      root: widget.controller,
      account: id,
      group: group,
      onExit: () => setState(() => _group = null),
    );
  }
}

class _CommunitySession extends StatefulWidget {
  const _CommunitySession(
      {super.key,
      required this.root,
      required this.account,
      required this.group,
      required this.onExit});
  final AppController root;
  final String account;
  final CommunityChoice group;
  final VoidCallback onExit;
  @override
  State<_CommunitySession> createState() => _CommunitySessionState();
}

class _CommunitySessionState extends State<_CommunitySession> {
  late final SupabaseClient _client;
  late final AppController _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final session = widget.root.remoteRepository!.client;
    final account = widget.account;
    final group = widget.group.id;
    // An in-flight request keeps the original scope even during a group switch.
    _client = SupabaseClient(SupabaseConfig.url, SupabaseConfig.publishableKey,
        headers: {'x-community-id': group}, accessToken: () async {
      final active = session.auth.currentSession;
      if (!mounted || active == null || active.user.id != account) {
        throw StateError('Oturum kapandı.');
      }
      return active.accessToken;
    });
    _controller = AppController(
      StorageService(widget.root.storage.preferences, scope: '$account:$group'),
      remoteRepository:
          SupabaseRepository(_client, session: session, communityId: group),
    )..loadCachedState();
    _controller.addListener(_theme);
    _start();
  }

  void _theme() {
    if (!mounted) return;
    if (_ready && !_controller.isAuthenticated) {
      setState(() { _ready = false; _failed = true; });
    }
    if (widget.root.darkMode != _controller.darkMode) {
      widget.root.setDarkMode(_controller.darkMode);
    }
  }

  Future<void> _start() async {
    if (_failed) setState(() => _failed = false);
    await _controller.syncInitialRemote();
    if (!mounted) return;
    setState(() {
      _ready = _controller.isAuthenticated && _controller.remoteConnected;
      _failed = !_ready;
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_theme);
    _controller.closeCommunity();
    _client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return Scaffold(
          appBar: AppBar(
              leading: BackButton(onPressed: widget.onExit),
              title: Text(widget.group.name)),
          body: Center(
              child: _failed
                  ? FilledButton.icon(
                      onPressed: _start,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Topluluk açılamadı. Tekrar dene'))
                  : const CircularProgressIndicator()));
    }
    return MemberPresence(controller: _controller, child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => HomeShell(
              controller: _controller,
              communityName: widget.group.name,
              onSwitch: widget.onExit,
            )));
  }
}

class PublicPreview extends StatelessWidget {
  const PublicPreview(
      {super.key,
      required this.demo,
      required this.onLogin,
      required this.onToggle});
  final bool demo;
  final VoidCallback? onLogin;
  final VoidCallback onToggle;

  static const games = [
    ('Martılar', 'Şimşekler', 4, 2),
    ('Çınar', 'Martılar', 2, 2),
    ('Şimşekler', 'Çınar', 1, 3),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final goals = games.fold(0, (sum, g) => sum + g.$3 + g.$4);
    return Scaffold(
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                  color: const Color(0xff103d2b),
                  borderRadius: BorderRadius.circular(24)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset('assets/store/app_icon_1024.png',
                            width: 64, height: 64)),
                    const SizedBox(height: 24),
                    Text(demo ? 'Örnek maçlar' : 'KadroKurucu',
                        style: theme.textTheme.headlineMedium?.copyWith(
                            color: Colors.white, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text(
                        demo
                            ? 'Demo · Tüm takımlar ve skorlar kurgusaldır.'
                            : 'Topluluğuna katıl, dengeli kadrolar kur ve maçlarını takip et.',
                        style:
                            const TextStyle(color: Colors.white, height: 1.5)),
                  ])),
          if (demo) ...[
            const SizedBox(height: 16),
            Text(
                '${games.length} maç  ·  $goals gol  ·  Maç başına ${(goals / games.length).toStringAsFixed(1)} gol',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final g in games)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 18, horizontal: 12),
                      child: Row(children: [
                        Expanded(child: Text(g.$1, textAlign: TextAlign.end)),
                        Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text('${g.$3} – ${g.$4}',
                                style: theme.textTheme.titleLarge?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w900))),
                        Expanded(child: Text(g.$2)),
                      ]))),
          ],
          const SizedBox(height: 22),
          if (onLogin != null)
            FilledButton.icon(
                onPressed: onLogin,
                icon: const Icon(Icons.login),
                label: const Text('Giriş yap veya üye ol'))
          else
            const Text(
                'Giriş hizmeti kullanılamıyor. Demo modunu deneyebilirsin.'),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: onToggle,
              child: Text(demo ? 'Geri dön' : 'Misafir olarak dene')),
        ]),
      ),
    ))));
  }
}
