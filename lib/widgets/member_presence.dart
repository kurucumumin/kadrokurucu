import 'dart:async';
import 'package:flutter/material.dart';
import '../services/app_controller.dart';

/// Send only a server-timestamped pulse while the app is foregrounded.
/// Multiple tabs / devices count as one account. No identities are displayed.
class MemberPresence extends StatefulWidget {
  final AppController controller;
  final Widget child;
  const MemberPresence({super.key, required this.controller, required this.child});
  @override
  State<MemberPresence> createState() => _MemberPresenceState();
}

class _MemberPresenceState extends State<MemberPresence> with WidgetsBindingObserver {
  Timer? _timer;
  bool _foreground = true;
  bool _inFlight = false;
  String? _user;
  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_authChanged);
    _authChanged();
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => _pulse());
  }
  @override
  void didUpdateWidget(covariant MemberPresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_authChanged);
      widget.controller.addListener(_authChanged);
      _user = null;
      _authChanged();
    }
  }
  void _authChanged() {
    final user = widget.controller.appUser?.userId;
    if (user == _user) return;
    _user = user;
    if (user != null) unawaited(_pulse());
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(_pulse());
  }
  Future<void> _pulse() async {
    final repo = widget.controller.remoteRepository;
    if (!_foreground || _inFlight || _user == null || repo == null ||
        repo.currentUserId != _user) return;
    _inFlight = true;
    try { await repo.heartbeat(); } catch (_) {
      // Presence must not block sign-in or other application functions.
    } finally { _inFlight = false; }
  }
  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.removeListener(_authChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => widget.child;
}

class AdminMemberCounts extends StatefulWidget {
  final AppController controller;
  const AdminMemberCounts({super.key, required this.controller});
  @override
  State<AdminMemberCounts> createState() => _AdminMemberCountsState();
}

class _AdminMemberCountsState extends State<AdminMemberCounts> {
  Timer? _timer;
  int? _total, _online;
  bool _loading = false, _failed = false;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }
  Future<void> _load() async {
    final repo = widget.controller.remoteRepository;
    if (_loading || !widget.controller.isAdmin || repo == null) return;
    final user = widget.controller.appUser?.userId;
    setState(() => _loading = true);
    try {
      final counts = await repo.memberCounts();
      if (mounted && widget.controller.isAdmin && user == widget.controller.appUser?.userId) {
        setState(() { _total = (counts['total'] as num).toInt(); _online = (counts['online'] as num).toInt(); _failed = false; });
      }
    } catch (_) {
      if (mounted) setState(() { _failed = true; _total = null; _online = null; });
    } finally { if (mounted) setState(() => _loading = false); }
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    if (!widget.controller.isAdmin) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    Widget stat(String label, int? value, IconData icon, Color color) => Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color), const SizedBox(height: 6),
        Text(value?.toString() ?? '—', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
        Text(label),
      ]),
    );
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Expanded(child: Text('Topluluk üye durumu', style: TextStyle(fontWeight: FontWeight.w900))),
          IconButton(tooltip: 'Yenile', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh))]),
        Row(children: [stat('Kayıtlı üye', _total, Icons.people_outline, scheme.primary),
          stat('Online üye', _online, Icons.circle, Colors.green)]),
        const SizedBox(height: 8),
        Text('Online: bu toplulukta son 2 dakika içinde aktif oturum.', style: Theme.of(context).textTheme.bodySmall),
        if (_loading) const LinearProgressIndicator(),
        if (_failed) const Text('Üye bilgisi alınamadı. Tekrar yenileyin.'),
      ],
    )));
  }
}
