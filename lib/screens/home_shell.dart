import 'package:flutter/material.dart';

import '../models/user_role.dart';
import '../models/app_version.dart';
import '../models/sport_type.dart';
import 'sport_landing_page.dart';
import 'community_page.dart';
import 'team_fund_page.dart';
import '../services/team_fund_repository.dart';
import '../services/app_controller.dart';
import '../services/sport_catalog_repository.dart';
import '../ui/responsive.dart';
import '../widgets/account_settings_sheet.dart';
import '../widgets/identity_chooser_dialog.dart';
import '../widgets/notification_center.dart';
import 'dashboard_page.dart';
import 'match_history_page.dart';
import 'player_pool_page.dart';
import 'stats_hub_page.dart';
import 'team_builder_page.dart';

class HomeShell extends StatefulWidget {
  final AppController controller;

  final String communityName;
  final VoidCallback onSwitch;
  const HomeShell({super.key, required this.controller, required this.communityName, required this.onSwitch});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  late SportType _sport;

  void _selectSport(SportType sport) {
    if (_sport == sport) return;
    setState(() => _sport = sport);
    widget.controller.storage.preferences.setString('kadrokurucu_sport_v1', sport.name);
  }
  String? _notificationMatchId;
  int _notificationRequestId = 0;

  static const _destinations = [
    NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Ana Sayfa'),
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
    _sport = SportType.parse(widget.controller.storage.preferences.getString('kadrokurucu_sport_v1'));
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
    if (widget.controller.cloudEnabled) {
      try {
        await widget.controller.refreshFromRemote();
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Güncel maç verileri alınamadı; kayıtlı bilgiler gösteriliyor.')),
        );
      }
    }
    if (!mounted) return;
    _selectSport(SportType.football);
    setState(() {
      _index = 3;
      _notificationMatchId = matchId;
      _notificationRequestId++;
    });
  }

  void _openMatch(String matchId) {
    _selectSport(SportType.football);
    setState(() {
      _index = 3;
      _notificationMatchId = matchId;
      _notificationRequestId++;
    });
  }

  Future<void> _refreshCloud() async {
    try {
      await widget.controller.refreshFromRemote();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bilgiler güncellendi.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bağlantı kurulamadı. Daha sonra tekrar dene.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1000;
    final compact = width < AppBreakpoints.compact;
    final veryCompact = width < 380;
    final scheme = Theme.of(context).colorScheme;
    final selectedPlayer = widget.controller.selectedPlayer;
    final role = widget.controller.currentRole;

    final pages = <Widget>[
      DashboardPage(controller: widget.controller, onNavigate: (index) => setState(() => _index = index), onOpenMatch: _openMatch, onAccount: _openAccount),
      TeamBuilderPage(controller: widget.controller),
      PlayerPoolPage(controller: widget.controller),
      MatchHistoryPage(
        controller: widget.controller,
        focusMatchId: _notificationMatchId,
        focusRequestId: _notificationRequestId,
        isActive: _index == 3 && _sport.available,
      ),
      StatsHubPage(controller: widget.controller),
    ];
    final pageStack = IndexedStack(index: _index, children: pages);

    final profileLabel = selectedPlayer == null
        ? (widget.controller.appUser?.displayName ?? role?.label ?? 'Hesap')
        : width < 760
            ? selectedPlayer.name.split(' ').first
            : selectedPlayer.name;

    final header = Container(
      height: compact ? 64 : 72,
      padding: EdgeInsets.symmetric(horizontal: desktop ? 28 : (veryCompact ? 8 : 12)),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: .55)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: compact ? 38 : 42,
            height: compact ? 38 : 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_sport.start, _sport.end],
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(13), child: Image.asset('assets/store/app_icon_1024.png', fit: BoxFit.cover)),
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
                  'Dengeli takımlar. Hazır maç. · v$appVersion',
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
                ? 'Oyuncu bağlantısı ve hesap ayarları'
                : '${selectedPlayer.name}${role == null ? '' : ' • ${role.label}'}',
            child: compact
                ? IconButton.filledTonal(
                    onPressed: _openAccount,
                    tooltip: selectedPlayer?.name ?? 'Hesap',
                    icon: Icon(
                      selectedPlayer == null
                          ? Icons.person_outline
                          : role == UserRole.admin
                              ? Icons.admin_panel_settings
                              : role == UserRole.organizer
                                  ? Icons.shield_outlined
                              : Icons.account_circle_outlined,
                      color: role == UserRole.admin ? const Color(0xffb8860b) : null,
                    ),
                  )
                : ActionChip(
                    onPressed: _openAccount,
                    avatar: Icon(
                      selectedPlayer == null
                          ? Icons.visibility_outlined
                          : role == UserRole.admin
                              ? Icons.admin_panel_settings
                              : role == UserRole.organizer
                                  ? Icons.shield_outlined
                              : Icons.verified_user_outlined,
                      color: role == UserRole.admin ? const Color(0xffb8860b) : null,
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
                        ? scheme.surfaceContainerHighest.withValues(alpha: .5)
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
                  ? 'Bulut bağlantısı aktif • yenile'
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

    final selector = Column(mainAxisSize: MainAxisSize.min, children: [
      SportSelector(selected: _sport, onChanged: _selectSport),
      if (widget.controller.isAuthenticated && widget.controller.remoteRepository != null)
        Padding(padding: const EdgeInsets.fromLTRB(12,0,12,8), child: Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.center, children: [
          OutlinedButton.icon(icon: const Icon(Icons.swap_horiz), label: Text(widget.communityName, maxLines:1,overflow:TextOverflow.ellipsis),onPressed:widget.onSwitch),
          OutlinedButton.icon(icon: const Icon(Icons.emoji_events_outlined), label: const Text('Ligler'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CommunityPage(client: widget.controller.remoteRepository!.client, groupId:widget.controller.remoteRepository!.communityId!, userId:widget.controller.appUser!.userId)))),
          OutlinedButton.icon(icon: const Icon(Icons.savings_outlined), label: const Text('Ortak havuz'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TeamFundPage(repository: TeamFundRepository(widget.controller.remoteRepository!.client), canManage: widget.controller.canManageMatches)))),
        ])),
    ]);
    final sportPage = Theme(
      data: Theme.of(context).copyWith(colorScheme: ColorScheme.fromSeed(seedColor: _sport.end, brightness: Theme.of(context).brightness)),
      child: _sport.available ? const SizedBox.shrink() : SportLandingPage(sport: _sport, onFootball: () => _selectSport(SportType.football), repository: widget.controller.remoteRepository == null ? null : SportCatalogRepository(widget.controller.remoteRepository!.client), playerId: widget.controller.appUser?.playerId, userId: widget.controller.appUser?.userId, canManage: widget.controller.appUser != null && widget.controller.canManageMatches),
    );
    final content = IndexedStack(index: _sport.available ? 0 : 1, children: [pageStack, sportPage]);

    if (!desktop) {
      return Scaffold(
        appBar: PreferredSize(
          preferredSize: Size.fromHeight(compact ? 64 : 72),
          child: SafeArea(bottom: false, child: header),
        ),
        body: Column(children: [selector, Expanded(child: content)]),
        bottomNavigationBar: !_sport.available ? null : SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: _index,
            labelBehavior: width < 420 ? NavigationDestinationLabelBehavior.onlyShowSelected : NavigationDestinationLabelBehavior.alwaysShow,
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
            selector,
            Expanded(
              child: Row(
                children: [
                  if (_sport.available) NavigationRail(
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
                  if (_sport.available) VerticalDivider(
                    width: 1,
                    color: scheme.outlineVariant.withValues(alpha: .55),
                  ),
                  Expanded(child: content),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
