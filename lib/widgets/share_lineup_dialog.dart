import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../services/team_generator.dart';
import '../ui/responsive.dart';
import 'football_field.dart';
import 'team_jersey.dart';

class ShareLineupDialog extends StatefulWidget {
  final TeamResult result;
  final Color teamAColor;
  final Color teamBColor;
  final String title;
  final JerseyStyle jerseyA, jerseyB;
  final String nameA, nameB;

  const ShareLineupDialog({
    super.key,
    required this.result,
    required this.teamAColor,
    required this.teamBColor,
    required this.title,
    this.jerseyA = JerseyStyle.solid, this.jerseyB = JerseyStyle.solid,
    this.nameA = 'Takım A', this.nameB = 'Takım B',
  });

  @override
  State<ShareLineupDialog> createState() => _ShareLineupDialogState();
}

class _ShareLineupDialogState extends State<ShareLineupDialog> {
  final GlobalKey _captureKey = GlobalKey();
  bool _sharing = false;

  Future<Uint8List?> _capture() async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final boundary = _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final bytes = await _capture();
      if (!mounted) return;
      if (bytes == null) throw Exception('Görsel oluşturulamadı.');
      final fileName = 'kadrokurucu_${DateTime.now().millisecondsSinceEpoch}.png';
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
  ShareParams(
    files: [
      XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: fileName,
      ),
    ],
    fileNameOverrides: [fileName],
    text: '${widget.title} • KadroKurucu\nhttps://kadrokurucu.com',
    sharePositionOrigin: box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size,
  ),
);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Paylaşım sırasında hata: $error')),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final compact = context.isCompact;

    final capture = RepaintBoundary(
      key: _captureKey,
      child: Container(
        width: 920,
        padding: const EdgeInsets.all(24),
        color: const Color(0xFFF5F7F1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1B5E20), Color(0xFF43A047)],
                    ),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(Icons.sports_soccer, color: Colors.white, size: 29),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          color: Color(0xFF1E261F),
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${result.formation.teamSize.label} • ${result.formation.name} • Denge ${result.balancePercent.round()}%',
                        style: const TextStyle(
                          color: Color(0xFF667066),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Text(
                  'kadrokurucu.com',
                  style: TextStyle(
                    color: Color(0xFF1B5E20),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: FootballField(
                    title: widget.nameA,
                    jerseyStyle: widget.jerseyA,
                    formation: result.formation,
                    slots: result.teamASlots,
                    teamColor: widget.teamAColor,
                    shareMode: true,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: FootballField(
                    title: widget.nameB,
                    jerseyStyle: widget.jerseyB,
                    formation: result.formation,
                    slots: result.teamBSlots,
                    teamColor: widget.teamBColor,
                    shareMode: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final body = Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(compact ? 12 : 20, 12, 8, 10),
          child: Row(
            children: [
              const Icon(Icons.ios_share_rounded),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Kadro Görseli',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                tooltip: 'Kapat',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (compact)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Text(
              'Önizlemeyi yakınlaştırmak için iki parmağınla hareket ettirebilirsin.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (compact) {
                return InteractiveViewer(
                  minScale: .35,
                  maxScale: 2.5,
                  constrained: false,
                  boundaryMargin: const EdgeInsets.all(120),
                  child: capture,
                );
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                scrollDirection: Axis.horizontal,
                child: capture,
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.all(compact ? 12 : 14),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _sharing ? null : _share,
                icon: _sharing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.ios_share_rounded),
                label: Text(
                  _sharing ? 'Görsel hazırlanıyor...' : 'PNG Olarak Paylaş',
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (compact) {
      return Dialog.fullscreen(child: body);
    }
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 820),
        child: body,
      ),
    );
  }

}