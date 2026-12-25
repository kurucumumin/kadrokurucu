import '../widgets/player_profile_sheet.dart';
import '../widgets/member_presence.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../models/player.dart';
import '../models/position.dart';
import '../models/user_role.dart';
import '../services/app_controller.dart';
import '../ui/responsive.dart';
import '../widgets/star_rating_input.dart';

class PlayerPoolPage extends StatefulWidget {
  final AppController controller;

  const PlayerPoolPage({super.key, required this.controller});

  @override
  State<PlayerPoolPage> createState() => _PlayerPoolPageState();
}

class _PlayerPoolPageState extends State<PlayerPoolPage> {
  final _searchController = TextEditingController();
  Position? _filter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showPlayerDialog({Player? player}) async {
    if (!widget.controller.canManagePlayers) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Oyuncu yönetimi için Organizatör veya Admin hesabı gerekli.'),
        ),
      );
      return;
    }

    final nameController = TextEditingController(text: player?.name ?? '');
    Position position = player?.position ?? Position.midfield;
    double rating = player?.rating ?? 3.5;
    final extra = <Position>{...?player?.additionalPositions};

    Widget form(
      BuildContext sheetContext,
      StateSetter setLocalState, {
      required bool compact,
    }) {
      Future<void> save() async {
        final name = nameController.text.trim();
        if (name.isEmpty) {
          ScaffoldMessenger.of(sheetContext).showSnackBar(
            const SnackBar(content: Text('Oyuncu adı boş olamaz.')),
          );
          return;
        }
        if (widget.controller.hasPlayerNamed(name, exceptId: player?.id)) {
          ScaffoldMessenger.of(sheetContext).showSnackBar(
            const SnackBar(content: Text('Bu isimde bir oyuncu zaten var.')),
          );
          return;
        }
        try {
          if (player == null) {
            await widget.controller.addPlayer(
              name: name,
              position: position,
              rating: rating,
              additionalPositions: extra.where((p) => p != position).toList(),
            );
          } else {
            await widget.controller.updatePlayer(
              player.copyWith(name: name, position: position, rating: rating, additionalPositions: extra.where((p) => p != position).toList()),
            );
          }
          if (sheetContext.mounted) Navigator.pop(sheetContext, true);
        } catch (_) {
          if (!sheetContext.mounted) return;
          ScaffoldMessenger.of(sheetContext).showSnackBar(
            SnackBar(
              content: Text(widget.controller.syncError ?? 'Oyuncu kaydedilemedi.'),
            ),
          );
        }
      }

      final fields = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: nameController,
            autofocus: true,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
  labelText: 'Oyuncu adı',
  helperText: player == null
      ? 'Başka branşta kayıtlı aynı isim futbol havuzuna eklenir.'
      : null,
  prefixIcon: const Icon(Icons.person_outline),
),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Position>(
            value: position,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Ana mevki',
              prefixIcon: Icon(Icons.sports_soccer_outlined),
            ),
            items: Position.values
                .map(
                  (item) => DropdownMenuItem(
                    value: item,
                    child: Text(positionToText(item)),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) setLocalState(() { position = value; extra.remove(value); });
            },
          ),
          const SizedBox(height: 12),
          const Text('Ek mevkiler', style: TextStyle(fontWeight: FontWeight.w800)),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final p in Position.values.where((p) => p != position))
              FilterChip(label: Text(positionToText(p)), selected: extra.contains(p),
                onSelected: (v) => setLocalState(() { if (v) { extra.add(p); } else { extra.remove(p); } })),
          ]),
          const SizedBox(height: 18),
          const Text('Oyuncu rating' , style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          StarRatingInput(
            value: rating,
            onChanged: (value) => setLocalState(() => rating = value),
          ),
        ],
      );

      if (!compact) {
        return AlertDialog(
          title: Text(player == null ? 'Yeni Oyuncu' : 'Oyuncuyu Düzenle'),
          scrollable: true,
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: fields,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(sheetContext, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton.icon(
              onPressed: save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Kaydet'),
            ),
          ],
        );
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          4,
          18,
          18 + MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      player == null ? 'Yeni Oyuncu' : 'Oyuncuyu Düzenle',
                      style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    onPressed: () => Navigator.pop(sheetContext, false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              fields,
              const SizedBox(height: 20),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: save,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Oyuncuyu Kaydet'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final compact = context.isCompact;
    final saved = compact
        ? await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (sheetContext) => StatefulBuilder(
              builder: (context, setLocalState) => form(
                sheetContext,
                setLocalState,
                compact: true,
              ),
            ),
          )
        : await showDialog<bool>(
            context: context,
            builder: (dialogContext) => StatefulBuilder(
              builder: (context, setLocalState) => form(
                dialogContext,
                setLocalState,
                compact: false,
              ),
            ),
          );

    nameController.dispose();
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Oyuncu havuzu güncellendi.')),
      );
    }
  }


  Future<void> _createInvite(Player player) async {
    try {
      final invite = await widget.controller.createPlayerInvite(player.id);
      if (!mounted) return;
      final link = Uri.base.replace(
        queryParameters: {
          ...Uri.base.queryParameters,
          'invite': invite.code,
        },
      ).toString();

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Oyuncu daveti'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${player.name} için tek kullanımlık davet hazır.',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    invite.code,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(link),
                  const SizedBox(height: 10),
                  Text(
                    'Davet ${invite.expiresAt.toLocal().day.toString().padLeft(2, '0')}.${invite.expiresAt.toLocal().month.toString().padLeft(2, '0')}.${invite.expiresAt.toLocal().year} tarihine kadar geçerli ve bir kez kullanılabilir.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: link));
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('Davet bağlantısı kopyalandı.')),
                  );
                },
                icon: const Icon(Icons.copy_all_outlined),
                label: const Text('Kopyala'),
              ),
              FilledButton.icon(
                onPressed: () async {
  final box = dialogContext.findRenderObject() as RenderBox?;

  await SharePlus.instance.share(
    ShareParams(
      text: 'KadroKurucu davetin: ${invite.code}\n$link',
      subject: '${player.name} • KadroKurucu daveti',
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
},
                icon: const Icon(Icons.share_outlined),
                label: const Text('Paylaş'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Kapat'),
              ),
            ],
          );
        },
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _delete(Player player) async {
    if (!widget.controller.canManagePlayers) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Futbol havuzundan kaldır?'),
        content: Text('${player.name} futbol havuzundan kaldırılacak. Diğer branşları, hesabı ve geçmiş maç kayıtları korunur.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton.tonal(onPressed: () => Navigator.pop(context, true), child: const Text('Sil')),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await widget.controller.removePlayer(player.id);
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.controller.syncError ?? 'Oyuncu silinemedi.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final query = _searchController.text.trim().toLowerCase();
        final players = widget.controller.footballPlayers.where((player) {
          final matchesSearch = query.isEmpty || player.name.toLowerCase().contains(query);
          final matchesPosition = _filter == null || player.positions.contains(_filter);
          return matchesSearch && matchesPosition;
        }).toList()
          ..sort((a, b) {
            final selectedId = widget.controller.selectedPlayerId;
            if (selectedId != null) {
              if (a.id == selectedId && b.id != selectedId) return -1;
              if (b.id == selectedId && a.id != selectedId) return 1;
            }
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });

        return ResponsivePage(
          maxWidth: 1050,
          child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _HeroCard(
                    title: 'Oyuncu Havuzu',
                    subtitle: 'Oyuncularını bir kez kaydet, her maçta sadece katılacak kişileri seç.',
                    icon: Icons.groups_2_rounded,
                    trailing: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (widget.controller.selectedPlayer != null)
                          Chip(
                            avatar: const Icon(Icons.person, size: 17),
                            label: Text(
                              'Sen: ${widget.controller.selectedPlayer!.name}',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        FilledButton.icon(
                          onPressed: widget.controller.canManagePlayers ? () => _showPlayerDialog() : null,
                          icon: const Icon(Icons.person_add_alt_1),
                          label: const Text('Yeni Oyuncu'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (widget.controller.isAdmin) ...[
                    AdminMemberCounts(key: ValueKey(widget.controller.appUser?.userId), controller: widget.controller),
                    _adminRolePanel(),
                    const SizedBox(height: 14),
                  ],
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < 650;
                      final search = TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'Oyuncu ara...',
                          prefixIcon: Icon(Icons.search),
                        ),
                      );
                      final filter = DropdownButtonFormField<String>(
                        value: _filter?.name ?? 'all',
                        decoration: const InputDecoration(labelText: 'Mevki filtresi'),
                        items: [
                          const DropdownMenuItem<String>(value: 'all', child: Text('Tüm mevkiler')),
                          ...Position.values.map(
                            (item) => DropdownMenuItem<String>(value: item.name, child: Text(positionToText(item))),
                          ),
                        ],
                        onChanged: (value) => setState(() {
                          if (value == null || value == 'all') {
                            _filter = null;
                          } else {
                            _filter = Position.values.firstWhere((item) => item.name == value);
                          }
                        }),
                      );
                      return narrow
                          ? Column(children: [search, const SizedBox(height: 10), filter])
                          : Row(children: [Expanded(flex: 2, child: search), const SizedBox(width: 12), Expanded(child: filter)]);
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text('${widget.controller.footballPlayers.length} kayıtlı oyuncu', style: const TextStyle(fontWeight: FontWeight.w800)),
                      const Spacer(),
                      if (query.isNotEmpty || _filter != null)
                        Text('${players.length} sonuç', style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (players.isEmpty)
                    _EmptyState(
                      icon: Icons.group_add_outlined,
                      title: widget.controller.footballPlayers.isEmpty ? 'Henüz oyuncu yok' : 'Eşleşen oyuncu bulunamadı',
                      subtitle: widget.controller.footballPlayers.isEmpty
                          ? 'İlk oyuncunu ekleyerek kalıcı oyuncu havuzunu oluşturmaya başla.'
                          : 'Arama veya filtreyi değiştir.',
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 900 ? 2 : 1;
                        const gap = 12.0;
                        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: players.map((player) => SizedBox(width: width, child: _playerCard(player))).toList(),
                        );
                      },
                    ),
                ],
          ),
        );
      },
    );
  }

  Widget _adminRolePanel() {
    final scheme = Theme.of(context).colorScheme;
    return ExpansionTile(
      collapsedBackgroundColor: scheme.secondaryContainer.withOpacity(.22),
      backgroundColor: scheme.secondaryContainer.withOpacity(.15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: const Icon(Icons.admin_panel_settings_outlined),
      title: const Text('Kullanıcı Yetkileri', style: TextStyle(fontWeight: FontWeight.w900)),
      subtitle: const Text('Admin olarak kayıtlı hesapların rollerini yönet.'),
      children: widget.controller.appUsers.map((user) {
        final rolePicker = DropdownButtonFormField<UserRole>(
          value: user.role,
          decoration: const InputDecoration(isDense: true, labelText: 'Yetki'),
          items: UserRole.values
              .map((role) => DropdownMenuItem(value: role, child: Text(role.label)))
              .toList(),
          onChanged: user.isOwner || user.userId == widget.controller.appUser?.userId
              ? null
              : (role) async {
                  if (role == null) return;
                  try {
                    await widget.controller.updateUserRole(user.userId, role);
                  } catch (error) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                    );
                  }
                },
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final info = ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(
                  user.displayName ?? (user.email.isEmpty ? user.userId : user.email),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(user.playerId == null ? 'Oyuncu profili bağlı değil' : 'Oyuncu #${user.playerId}'),
              );
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [info, rolePicker],
                );
              }
              return Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: 12),
                  SizedBox(width: 170, child: rolePicker),
                ],
              );
            },
          ),
        );
      }).toList(),
    );
  }

  Widget _playerCard(Player player) {
    final scheme = Theme.of(context).colorScheme;
    final isMe = widget.controller.selectedPlayerId == player.id;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isMe
            ? scheme.primaryContainer.withOpacity(.55)
            : scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isMe ? scheme.primary : scheme.outlineVariant.withOpacity(.55),
          width: isMe ? 1.8 : 1,
        ),
        boxShadow: isMe
            ? [
                BoxShadow(
                  color: scheme.primary.withOpacity(.10),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: Row(
        children: [
          InkWell(onTap: () => showPlayerProfile(context, widget.controller, player), borderRadius: BorderRadius.circular(40), child: CircleAvatar(
            radius: 24,
            backgroundColor:
                isMe ? scheme.primary : scheme.primaryContainer,
            child: Text(
              player.name.isEmpty ? '?' : player.name[0].toUpperCase(),
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: isMe ? scheme.onPrimary : scheme.onPrimaryContainer,
              ),
            ),
          )),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: InkWell(onTap: () => showPlayerProfile(context, widget.controller, player), child: Text(
                        player.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      )),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'SEN',
                          style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  children: [
                    Text(
                      player.positions.map(positionToText).join(" / "),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                    Text(
                      '★ ${player.rating.toStringAsFixed(1)}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (!context.isCompact) IconButton(tooltip: 'Oyuncu profili', onPressed: () => showPlayerProfile(context, widget.controller, player), icon: const Icon(Icons.badge_outlined)),
          if (context.isCompact && widget.controller.canManagePlayers)
            PopupMenuButton<String>(
              tooltip: 'Oyuncu işlemleri',
              onSelected: (value) {
                if (value == 'invite') _createInvite(player);
                if (value == 'edit') _showPlayerDialog(player: player);
                if (value == 'delete') _delete(player);
              },
              itemBuilder: (context) => [
                if (player.authUserId == null)
                  const PopupMenuItem(
                    value: 'invite',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.person_add_alt_1_outlined),
                      title: Text('Davet oluştur'),
                    ),
                  ),
                const PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Düzenle'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_outline),
                    title: Text('Sil'),
                  ),
                ),
              ],
            )
          else if (!context.isCompact) ...[
            if (widget.controller.canManagePlayers && player.authUserId == null)
              IconButton(
                tooltip: 'Davet oluştur',
                onPressed: () => _createInvite(player),
                icon: const Icon(Icons.person_add_alt_1_outlined),
              ),
            IconButton(
              tooltip: widget.controller.canManagePlayers ? 'Düzenle' : 'Organizatör yetkisi gerekli',
              onPressed: widget.controller.canManagePlayers ? () => _showPlayerDialog(player: player) : null,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: widget.controller.canManagePlayers ? 'Sil' : 'Organizatör yetkisi gerekli',
              onPressed: widget.controller.canManagePlayers ? () => _delete(player) : null,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ],
      ),
    );
  }

}

class _HeroCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget trailing;

  const _HeroCard({required this.title, required this.subtitle, required this.icon, required this.trailing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [scheme.primaryContainer.withOpacity(.78), scheme.surface]),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.primary.withOpacity(.12)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final info = Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(16)),
                child: Icon(icon, color: scheme.onPrimary, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          );
          if (constraints.maxWidth < 650) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [info, const SizedBox(height: 14), trailing]);
          }
          return Row(children: [Expanded(child: info), const SizedBox(width: 20), trailing]);
        },
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyState({required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.5)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: scheme.primary),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Text(subtitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}
