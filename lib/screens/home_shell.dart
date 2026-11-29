import 'package:flutter/material.dart';

import '../models/user_role.dart';
import '../services/app_controller.dart';
import '../ui/responsive.dart';
import '../widgets/account_settings_sheet.dart';
import '../widgets/identity_chooser_dialog.dart';
import '../widgets/notification_center.dart';
import 'match_history_page.dart';
import 'player_pool_page.dart';
import 'stats_hub_page.dart';
import 'team_builder_page.dart';

class HomeShell extends StatefulWidget {
  final AppController controller;

  const HomeShell({super.key, required this.controller});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  bool _startupPromptShown = false;
  String? _notificationMatchId;
  int _notificationRequestId = 0;

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.auto_awesome_mosaic_outlined),
      selectedIcon: Icon(Icons.auto_awesome_mosaic),
      label: 'Kadro',
    ),
    NavigationDestination(
      icon: Icon(Icons.groups_2_outlined),
      selectedIcon: Icon(Icons.groups_2),
      label: 'Oyuncular',
    ),
    NavigationDestination(
      icon: Icon(Icons.history_outlined),
      selectedIcon: Icon(Icons.history),
      label: 'Maçlar',
    ),
    NavigationDestination(
      icon: Icon(Icons.insights_outlined),
      selectedIcon: Icon(Icons.insights),
      label: 'İstatistik',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showStartupIdentity());
  }

  Future<void> _showStartupIdentity() async {
    if (!mounted || _startupPromptShown) return;
    // Wait until Supabase has restored the current account/profile. Without
    // this guard the guest/login sheet can flash briefly for returning users
    // while the background startup sync is still running.
    if (!widget.controller.initialCloudSyncComplete) return;
    _startupPromptShown = true;
    if (widget.controller.isAuthenticated && widget.controller.selectedPlayer != null) {
      return;
    }
    await showIdentityChooserDialog(
      context,
      widget.controller,
      allowCancel: false,
    );
  }

  Future<void> _changeIdentity() async {
    await showIdentityChooserDialog(
      context,
      widget.controller,
      allowCancel: true,
    );
  }

  Future<void> _openAccount() async {
    if (!widget.controller.isAuthenticated) {
      await _changeIdentity();
      return;
    }
    await showAccountSettings(
      context,
      widget.controller,
      onChangeIdentity: _changeIdentity,
    );
  }


  Future<void> _openNotifications() async {
    final matchId = await showNotificationCenter(context, widget.controller);
    if (!mounted || matchId == null) return;
    setState(() {
      _index = 2;
      _notificationMatchId = matchId;
      _notificationRequestId++;
    });
  }

  Future<void> _refreshCloud() async {
    try {
      await widget.controller.refreshFromRemote();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Supabase verileri yenilendi.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.controller.syncError ?? 'Bulut verileri yenilenemedi.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_startupPromptShown && widget.controller.initialCloudSyncComplete) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showStartupIdentity());
    }
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1000;
    final compact = width < AppBreakpoints.compact;
    final veryCompact = width < 380;
    final scheme = Theme.of(context).colorScheme;
    final selectedPlayer = widget.controller.selectedPlayer;
    final role = widget.controller.currentRole;

    final pages = <Widget>[
      TeamBuilderPage(controller: widget.controller),
      PlayerPoolPage(controller: widget.controller),
      MatchHistoryPage(
        controller: widget.controller,
        focusMatchId: _notificationMatchId,
        focusRequestId: _notificationRequestId,
      ),
      StatsHubPage(controller: widget.controller),
    ];
    final pageStack = IndexedStack(index: _index, children: pages);

    final profileLabel = selectedPlayer == null
        ? 'Misafir'
        : width < 760
            ? selectedPlayer.name.split(' ').first
            : selectedPlayer.name;

    final header = Container(
      height: compact ? 64 : 72,
      padding: EdgeInsets.symmetric(horizontal: desktop ? 28 : (veryCompact ? 8 : 12)),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant.withOpacity(.55)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: compact ? 38 : 42,
            height: compact ? 38 : 42,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1B5E20), Color(0xFF43A047)],
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.sports_soccer, color: Colors.white),
          ),
          const SizedBox(width: 10),
          if (!compact)
            const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'KadroKurucu',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                ),
                Text(
                  'Dengeli takımlar. Hazır maç.',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ],
            )
          else if (!veryCompact)
            const Text(
              'KadroKurucu',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
          const Spacer(),
          Tooltip(
            message: selectedPlayer == null
                ? 'Misafir modu • giriş yapmak için dokun'
                : '${selectedPlayer.name}${role == null ? '' : ' • ${role.label}'}',
            child: compact
                ? IconButton.filledTonal(
                    onPressed: _openAccount,
                    tooltip: selectedPlayer?.name ?? 'Hesap',
                    icon: Icon(
                      selectedPlayer == null
                          ? Icons.person_outline
                          : role?.canManageMatches == true
                              ? Icons.admin_panel_settings_outlined
                              : Icons.account_circle_outlined,
                    ),
                  )
                : ActionChip(
                    onPressed: _openAccount,
                    avatar: Icon(
                      selectedPlayer == null
                          ? Icons.visibility_outlined
                          : role?.canManageMatches == true
                              ? Icons.admin_panel_settings_outlined
                              : Icons.verified_user_outlined,
                      size: 18,
                    ),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        profileLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    backgroundColor: selectedPlayer == null
                        ? scheme.surfaceContainerHighest.withOpacity(.5)
                        : scheme.primaryContainer,
                  ),
          ),
          if (widget.controller.isAuthenticated) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: widget.controller.unreadNotificationCount > 0
                ? 'Bildirimler • ${widget.controller.unreadNotificationCount} okunmamış'
                : 'Bildirimler',
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton.filledTonal(
                    onPressed: _openNotifications,
                    icon: Icon(
                      widget.controller.unreadNotificationCount > 0
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_outlined,
                    ),
                  ),
                  if (widget.controller.unreadNotificationCount > 0)
                    Positioned(
                      right: -2,
                      top: -4,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: scheme.error,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: scheme.surface, width: 2),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          widget.controller.unreadNotificationCount > 99
                              ? '99+'
                              : '${widget.controller.unreadNotificationCount}',
                          style: TextStyle(
                            color: scheme.onError,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (!compact &&
              (widget.controller.cloudEnabled || widget.controller.syncError != null)) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: widget.controller.remoteConnected
                  ? 'Supabase bağlı • yenile'
                  : widget.controller.syncError ?? 'Supabase bağlantısı yok',
              child: IconButton.filledTonal(
                onPressed: widget.controller.cloudEnabled ? _refreshCloud : null,
                icon: Icon(
                  widget.controller.remoteConnected
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_outlined,
                  color: widget.controller.remoteConnected
                      ? const Color(0xFF2E7D32)
                      : scheme.error,
                ),
              ),
            ),
          ],
          if (!compact) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: widget.controller.darkMode ? 'Açık tema' : 'Koyu tema',
              child: IconButton.filledTonal(
                onPressed: () =>
                    widget.controller.setDarkMode(!widget.controller.darkMode),
                icon: Icon(
                  widget.controller.darkMode
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (!desktop) {
      return Scaffold(
        appBar: PreferredSize(
          preferredSize: Size.fromHeight(compact ? 64 : 72),
          child: SafeArea(bottom: false, child: header),
        ),
        body: pageStack,
        bottomNavigationBar: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: _index,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (value) => setState(() => _index = value),
            destinations: _destinations,
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _index,
                    onDestinationSelected: (value) => setState(() => _index = value),
                    labelType: NavigationRailLabelType.all,
                    groupAlignment: -.72,
                    destinations: _destinations
                        .map(
                          (d) => NavigationRailDestination(
                            icon: d.icon,
                            selectedIcon: d.selectedIcon,
                            label: Text(d.label),
                          ),
                        )
                        .toList(),
                  ),
                  VerticalDivider(
                    width: 1,
                    color: scheme.outlineVariant.withOpacity(.55),
                  ),
                  Expanded(child: pageStack),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
