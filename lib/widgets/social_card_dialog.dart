import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

Future<void> showSocialCard(BuildContext context, {required String heading,
  required String headline, required String subtitle, required List<String> details}) async {
  await showDialog<void>(context: context, builder: (_) => _SocialCard(
    heading: heading, headline: headline, subtitle: subtitle, details: details));
}

class _SocialCard extends StatefulWidget {
  final String heading, headline, subtitle;
  final List<String> details;
  const _SocialCard({required this.heading, required this.headline,
    required this.subtitle, required this.details});
  @override
  State<_SocialCard> createState() => _SocialCardState();
}
class _SocialCardState extends State<_SocialCard> {
  final _key = GlobalKey();
  bool _busy = false;
  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary = _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('Kart bulunamadı.');
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (!mounted) return;
      if (data == null) throw StateError('PNG oluşturulamadı.');
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png', name: 'kadrokurucu.png')],
        fileNameOverrides: ['kadrokurucu.png'],
        text: '${widget.heading} • ${widget.headline}\nhttps://kadrokurucu.com',
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Paylaşım başarısız: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Paylaşım kartı'),
    content: SingleChildScrollView(child: SizedBox(width: 360, child: RepaintBoundary(key: _key,
      child: AspectRatio(aspectRatio: 1, child: Container(
        padding: const EdgeInsets.all(18),
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF102C20), Color(0xFF28733B)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
        child: DefaultTextStyle(style: const TextStyle(color: Colors.white, fontSize: 14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(children: [Icon(Icons.sports_soccer, color: Colors.white), SizedBox(width: 8), Expanded(child: Text('KADROKURUCU', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1)))]),
            const Spacer(),
            Text(widget.heading.toUpperCase(), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFB8E9A8), fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, child: Text(widget.headline, style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900))),
            Text(widget.subtitle, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
            const Spacer(),
            for (final detail in widget.details.take(3)) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(detail, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
            const Spacer(),
            const Text('kadrokurucu.com', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB8E9A8))),
          ],
        )),
      )),
    ))),
    actions: [TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Kapat')),
      FilledButton.icon(onPressed: _busy ? null : _share, icon: const Icon(Icons.share), label: Text(_busy ? 'Hazırlanıyor…' : 'PNG paylaş'))],
  );
}
