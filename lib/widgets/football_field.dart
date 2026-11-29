import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/formation.dart';
import '../models/player.dart';
import '../models/position.dart';

class FootballField extends StatelessWidget {
  final String title;
  final Formation formation;
  final Map<String, Player> slots;
  final String? selectedSlotId;
  final ValueChanged<String>? onPlayerTap;
  final void Function(String sourceSlotId, String targetSlotId)? onPlayerDrop;
  final Color teamColor;
  final bool shareMode;

  const FootballField({
    super.key,
    required this.title,
    required this.formation,
    required this.slots,
    this.selectedSlotId,
    this.onPlayerTap,
    this.onPlayerDrop,
    this.teamColor = const Color(0xFF1565C0),
    this.shareMode = false,
  });

  double _sumRating() => slots.values.fold(0.0, (sum, player) => sum + player.rating);
  double _averageRating() => slots.isEmpty ? 0 : _sumRating() / slots.length;

  Color _positionColor(Position position) {
    switch (position) {
      case Position.goalkeeper:
        return const Color(0xFFF57C00);
      case Position.leftBack:
      case Position.centerBack:
      case Position.rightBack:
        return const Color(0xFF1976D2);
      case Position.leftWing:
      case Position.midfield:
      case Position.rightWing:
        return const Color(0xFF8E24AA);
      case Position.striker:
        return const Color(0xFFE53935);
    }
  }

  Widget _playerCard(
    Player player, {
    required bool compact,
    required double width,
    required double height,
    required bool selected,
  }) {
    final roleColor = _positionColor(player.position);
    return Material(
      color: Colors.transparent,
      child: Container(
        width: width,
        height: height,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 5 : 8,
          vertical: compact ? 5 : 6,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(.97),
          borderRadius: BorderRadius.circular(compact ? 11 : 13),
          border: Border.all(
            color: selected ? const Color(0xFFFFC107) : teamColor.withOpacity(.20),
            width: selected ? 3 : 1,
          ),
          boxShadow: [
            BoxShadow(
              blurRadius: compact ? 7 : 10,
              offset: const Offset(0, 4),
              color: Colors.black.withOpacity(.14),
            ),
          ],
        ),
        child: compact
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF1E261F),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    positionToText(player.position),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: roleColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '★ ${player.rating.toStringAsFixed(1)}',
                    style: const TextStyle(
                      color: Color(0xFF1E261F),
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: roleColor.withOpacity(.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.sports_soccer, size: 16, color: roleColor),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF1E261F),
                            fontSize: 11,
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          positionToText(player.position),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            height: 1.05,
                            fontWeight: FontWeight.w800,
                            color: roleColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '★ ${player.rating.toStringAsFixed(1)}',
                    style: const TextStyle(
                      color: Color(0xFF1E261F),
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _interactiveCard({
    required FormationSlot slot,
    required Player player,
    required double cardWidth,
    required double cardHeight,
    required bool compact,
    required bool selected,
  }) {
    final card = _playerCard(
      player,
      compact: compact,
      width: cardWidth,
      height: cardHeight,
      selected: selected,
    );

    if (shareMode || (onPlayerTap == null && onPlayerDrop == null)) return card;

    final tapCard = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPlayerTap == null ? null : () => onPlayerTap!(slot.id),
      child: AnimatedScale(
        scale: selected ? 1.06 : 1,
        duration: const Duration(milliseconds: 150),
        child: card,
      ),
    );

    Widget interactive = tapCard;
    if (onPlayerDrop != null) {
      interactive = DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != slot.id,
        onAcceptWithDetails: (details) => onPlayerDrop!(details.data, slot.id),
        builder: (context, candidateData, rejectedData) {
          final targetActive = candidateData.isNotEmpty;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: targetActive
                  ? [
                      BoxShadow(
                        color: const Color(0xFFFFC107).withOpacity(.65),
                        blurRadius: 14,
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            ),
            child: LongPressDraggable<String>(
              data: slot.id,
              maxSimultaneousDrags: 1,
              feedback: Material(
                color: Colors.transparent,
                child: Transform.scale(
                  scale: 1.06,
                  child: _playerCard(
                    player,
                    compact: compact,
                    width: cardWidth,
                    height: cardHeight,
                    selected: true,
                  ),
                ),
              ),
              childWhenDragging: Opacity(opacity: .30, child: tapCard),
              child: tapCard,
            ),
          );
        },
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: '${player.name}, ${positionToText(player.position)}',
      child: interactive,
    );
  }

  Widget _placeSlot({
    required FormationSlot slot,
    required Player player,
    required double fieldWidth,
    required double fieldHeight,
    required double cardWidth,
    required double cardHeight,
    required bool compact,
  }) {
    const margin = 6.0;
    final desiredLeft = (fieldWidth * slot.x) - (cardWidth / 2);
    final desiredTop = (fieldHeight * slot.y) - (cardHeight / 2);
    final maxLeft = math.max(margin, fieldWidth - cardWidth - margin);
    final maxTop = math.max(margin, fieldHeight - cardHeight - margin);
    final safeLeft = desiredLeft.clamp(margin, maxLeft).toDouble();
    final safeTop = desiredTop.clamp(margin, maxTop).toDouble();
    final selected = selectedSlotId == slot.id;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      left: safeLeft,
      top: safeTop,
      width: cardWidth,
      height: cardHeight,
      child: _interactiveCard(
        slot: slot,
        player: player,
        cardWidth: cardWidth,
        cardHeight: cardHeight,
        compact: compact,
        selected: selected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Container(
      padding: EdgeInsets.all(shareMode ? 10 : 12),
      decoration: BoxDecoration(
        color: surface.withOpacity(shareMode ? .98 : .78),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: teamColor.withOpacity(.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 34,
                decoration: BoxDecoration(
                  color: teamColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      'Ort. ${_averageRating().toStringAsFixed(2)}  •  Toplam ${_sumRating().toStringAsFixed(1)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: teamColor.withOpacity(.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  formation.name,
                  style: TextStyle(fontWeight: FontWeight.w900, color: teamColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF176B2A), Color(0xFF2E8B3C), Color(0xFF176B2A)],
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final measuredWidth = constraints.maxWidth;
                    if (!measuredWidth.isFinite || measuredWidth <= 0) {
                      return const SizedBox(height: 420);
                    }
                    final fieldWidth = measuredWidth;
                    final compact = fieldWidth < 520;
                    final fieldHeight = shareMode
                        ? (fieldWidth * .82).clamp(330.0, 410.0).toDouble()
                        : compact
                            ? (fieldWidth * 1.42).clamp(400.0, 520.0).toDouble()
                            : (fieldWidth * .72).clamp(420.0, 500.0).toDouble();
                    final cardWidth = compact
                        ? (fieldWidth * .245).clamp(64.0, 96.0).toDouble()
                        : (fieldWidth * .27).clamp(112.0, 154.0).toDouble();
                    final cardHeight = compact ? 62.0 : 52.0;

                    return SizedBox(
                      width: fieldWidth,
                      height: fieldHeight,
                      child: Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          Positioned.fill(child: CustomPaint(painter: _FieldPainter())),
                          for (final formationSlot in formation.slots)
                            if (slots[formationSlot.id] != null)
                              _placeSlot(
                                slot: formationSlot,
                                player: slots[formationSlot.id]!,
                                fieldWidth: fieldWidth,
                                fieldHeight: fieldHeight,
                                cardWidth: cardWidth,
                                cardHeight: cardHeight,
                                compact: compact,
                              ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (!shareMode && onPlayerDrop != null) ...[
            const SizedBox(height: 8),
            Text(
              'İpucu: Oyuncuya dokunarak seçebilir veya uzun basıp başka oyuncunun üzerine sürükleyebilirsin.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}

class _FieldPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 28 || size.height <= 28) return;
    final paint = Paint()
      ..color = Colors.white.withOpacity(.64)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final rect = Rect.fromLTWH(14, 14, size.width - 28, size.height - 28);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)), paint);
    canvas.drawLine(Offset(rect.left, rect.center.dy), Offset(rect.right, rect.center.dy), paint);
    canvas.drawCircle(rect.center, math.min(34, rect.width * .12), paint);
    final goalWidth = rect.width * .55;
    final goalHeight = rect.height * .18;
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(rect.center.dx, rect.top + goalHeight / 2),
        width: goalWidth,
        height: goalHeight,
      ),
      paint,
    );
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(rect.center.dx, rect.bottom - goalHeight / 2),
        width: goalWidth,
        height: goalHeight,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
