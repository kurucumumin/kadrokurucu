import 'package:flutter/material.dart';

import '../models/match_event.dart';
import '../models/match_record.dart';

class MatchTimeline extends StatelessWidget {
  final MatchRecord match;
  final Future<void> Function(MatchEvent event)? onVideoTap;
  final Future<void> Function(MatchEvent event)? onAddVideo;

  const MatchTimeline({
    super.key,
    required this.match,
    this.onVideoTap,
    this.onAddVideo,
  });

  @override
  Widget build(BuildContext context) {
    final events = [...match.events]
      ..sort((a, b) {
        if (a.minute == null && b.minute == null) return 0;
        if (a.minute == null) return 1;
        if (b.minute == null) return -1;
        return a.minute!.compareTo(b.minute!);
      });

    if (events.isEmpty) {
      return const Text('Bu maç için olay kaydı bulunmuyor.');
    }

    int runningA = 0;
    int runningB = 0;
    final rows = <Widget>[];

    for (final event in events) {
      if (event.scoringTeam == 'A') runningA++;
      if (event.scoringTeam == 'B') runningB++;
      final score = event.type.affectsScore ? '$runningA-$runningB' : null;
      rows.add(
        _EventRow(
          match: match,
          event: event,
          score: score,
          onVideoTap: onVideoTap,
          onAddVideo: onAddVideo,
        ),
      );
    }

    return Column(children: rows);
  }
}

class _EventRow extends StatelessWidget {
  final MatchRecord match;
  final MatchEvent event;
  final String? score;
  final Future<void> Function(MatchEvent event)? onVideoTap;
  final Future<void> Function(MatchEvent event)? onAddVideo;

  const _EventRow({
    required this.match,
    required this.event,
    required this.score,
    required this.onVideoTap,
    required this.onAddVideo,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final playerTeamColor = event.team == 'A'
        ? Color(match.teamAColorValue)
        : Color(match.teamBColorValue);

    final icon = switch (event.type) {
      MatchEventType.goal => Icons.sports_soccer,
      MatchEventType.penaltyGoal => Icons.sports_score,
      MatchEventType.ownGoal => Icons.u_turn_left,
      MatchEventType.yellowCard => Icons.style,
      MatchEventType.redCard => Icons.crop_portrait,
      MatchEventType.substitution => Icons.swap_horiz,
      MatchEventType.injury => Icons.healing,
      MatchEventType.penaltyMissed => Icons.cancel_outlined,
      MatchEventType.penaltySaved => Icons.sports_handball,
    };

    final eventColor = switch (event.type) {
      MatchEventType.goal => scheme.primary,
      MatchEventType.penaltyGoal => Colors.teal.shade700,
      MatchEventType.ownGoal => Colors.deepOrange.shade700,
      MatchEventType.yellowCard => Colors.amber.shade800,
      MatchEventType.redCard => Colors.red.shade700,
      MatchEventType.substitution => Colors.blue.shade700,
      MatchEventType.injury => Colors.orange.shade800,
      MatchEventType.penaltyMissed => Colors.deepOrange.shade700,
      MatchEventType.penaltySaved => Colors.indigo.shade700,
    };

    final details = <String>[];
    if (event.assistPlayerName != null && event.assistPlayerName!.trim().isNotEmpty) {
      details.add('Asist: ${event.assistPlayerName}');
    }
    if (event.type == MatchEventType.penaltyGoal) {
      details.add('Penaltı golü');
    } else if (event.type == MatchEventType.ownGoal) {
      details.add('Kendi kalesine');
      details.add('Skor ${event.scoringTeam == 'A' ? 'Takım A' : 'Takım B'} lehine');
    } else if (event.type == MatchEventType.yellowCard) {
      details.add('Sarı kart');
    } else if (event.type == MatchEventType.redCard) {
      details.add('Kırmızı kart');
    } else if (event.type == MatchEventType.substitution) {
      if (event.relatedPlayerName != null) {
        details.add('Giren: ${event.relatedPlayerName}');
      }
    } else if (event.type == MatchEventType.injury) {
      details.add('Sakatlık');
    } else if (event.type == MatchEventType.penaltyMissed) {
      details.add('Penaltı kaçtı');
      if (event.relatedPlayerName != null) {
        details.add('Kaleci: ${event.relatedPlayerName}');
      }
    } else if (event.type == MatchEventType.penaltySaved) {
      details.add('Penaltı kurtardı');
      if (event.relatedPlayerName != null) {
        details.add('Şut: ${event.relatedPlayerName}');
      }
    }
    if (event.note != null && event.note!.trim().isNotEmpty) {
      details.add(event.note!.trim());
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(.24),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 42,
            child: Text(
              event.minute == null ? '? dk' : "${event.minute}'",
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: eventColor.withOpacity(.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: eventColor),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: playerTeamColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        event.playerName,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    details.join(' • '),
                    softWrap: true,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
                if (event.type.supportsGoalVideo &&
                    (event.hasVideo || onAddVideo != null)) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    children: [
                      if (event.hasVideo && onVideoTap != null)
                        _GoalVideoPreview(
                          durationSeconds: event.videoDurationSeconds,
                          eventColor: eventColor,
                          onTap: () => onVideoTap!(event),
                        ),
                      if (!event.hasVideo && onAddVideo != null)
                        TextButton.icon(
                          onPressed: () => onAddVideo!(event),
                          icon: const Icon(Icons.video_call_outlined, size: 18),
                          label: const Text('10 sn video ekle'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (score != null) ...[
            const SizedBox(width: 8),
            Container(
              constraints: const BoxConstraints(minWidth: 42),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: scheme.inverseSurface,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                score!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onInverseSurface,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GoalVideoPreview extends StatelessWidget {
  final int? durationSeconds;
  final Color eventColor;
  final VoidCallback onTap;

  const _GoalVideoPreview({
    required this.durationSeconds,
    required this.eventColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final durationLabel = durationSeconds == null ? null : '$durationSeconds sn';

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              height: 82,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: eventColor.withOpacity(.38),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    eventColor.withOpacity(.22),
                    scheme.surfaceContainerHighest.withOpacity(.78),
                  ],
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Icon(
                      Icons.sports_soccer,
                      size: 34,
                      color: eventColor.withOpacity(.16),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: eventColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: eventColor.withOpacity(.22),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Gol Videosu',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                durationLabel == null
                                    ? 'İzlemek için dokun'
                                    : '$durationLabel • İzlemek için dokun',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

