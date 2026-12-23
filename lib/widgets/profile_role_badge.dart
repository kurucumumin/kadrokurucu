import 'package:flutter/material.dart';
import '../models/user_role.dart';

class ProfileRoleBadge extends StatelessWidget {
  const ProfileRoleBadge({super.key, required this.role});
  final UserRole? role;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final admin = role == UserRole.admin;
    final organizer = role == UserRole.organizer;
    final color = admin ? const Color(0xff8c5b00) : organizer ? const Color(0xff174e92) : scheme.onSecondaryContainer;
    final background = admin ? const Color(0xffffe3a3) : organizer ? const Color(0xffd7e6ff) : scheme.secondaryContainer;
    return Tooltip(message: admin ? 'Sistem yöneticisi' : organizer ? 'Maç organizatörü' : role == null ? 'Misafir' : 'Oyuncu', child: Chip(
      visualDensity: VisualDensity.compact,
      side: BorderSide.none,
      backgroundColor: background,
      avatar: Icon(admin ? Icons.admin_panel_settings : organizer ? Icons.shield_outlined : role == null ? Icons.visibility_outlined : Icons.person_outline, color: color, size: 19),
      label: Text(admin ? 'Admin' : role?.label ?? 'Misafir', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
    ));
  }
}
