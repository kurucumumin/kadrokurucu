import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class GoalVideoDialog extends StatefulWidget {
  final String url;
  final String title;
  final Future<void> Function(String reason)? onReport;
  final Future<String> Function()? onBlockUploader;

  const GoalVideoDialog({
    super.key,
    required this.url,
    required this.title,
    this.onReport,
    this.onBlockUploader,
  });

  @override
  State<GoalVideoDialog> createState() => _GoalVideoDialogState();
}

class _GoalVideoDialogState extends State<GoalVideoDialog> {
  late final VideoPlayerController _controller;
  late final Future<void> _initialized;
  Timer? _controlsTimer;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller.addListener(_handleVideoState);
    _initialized = _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    await _controller.initialize();
    if (!mounted) return;
    setState(() => _showControls = true);
    _scheduleControlsHide(force: true);
  }

  void _handleVideoState() {
    if (!mounted || !_controller.value.isInitialized) return;
    final value = _controller.value;
    final ended = value.duration > Duration.zero &&
        value.position >= value.duration - const Duration(milliseconds: 150);
    if (ended && _showControls == false) {
      _controlsTimer?.cancel();
      setState(() => _showControls = true);
    }
  }

  void _scheduleControlsHide({bool force = false}) {
    _controlsTimer?.cancel();
    if (!force && !_controller.value.isPlaying) return;
    _controlsTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      if (!force && !_controller.value.isPlaying) return;
      setState(() => _showControls = false);
    });
  }

  Future<void> _togglePlayback() async {
    final value = _controller.value;
    final ended = value.duration > Duration.zero &&
        value.position >= value.duration - const Duration(milliseconds: 150);

    if (value.isPlaying) {
      await _controller.pause();
      _controlsTimer?.cancel();
      if (mounted) {
        setState(() => _showControls = true);
        _scheduleControlsHide(force: true);
      }
      return;
    }

    if (ended) {
      await _controller.seekTo(Duration.zero);
    }
    await _controller.play();
    if (!mounted) return;
    setState(() => _showControls = true);
    _scheduleControlsHide();
  }



  Future<void> _blockUploader() async {
    final onBlock = widget.onBlockUploader;
    if (onBlock == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kullanıcıyı engelle?'),
        content: const Text(
          'Bu kullanıcının yüklediği gol videolarını artık görüntüleyemeyeceksin. Engeli daha sonra Hesap ve Ayarlar bölümünden kaldırabilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Engelle'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final name = await onBlock();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$name engellendi.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _reportVideo() async {
    final onReport = widget.onReport;
    if (onReport == null) return;
    String reason = 'Uygunsuz içerik';
    final submit = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Videoyu bildir'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Bu videoyu neden bildirmek istiyorsun?'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: reason,
                items: const [
                  'Uygunsuz içerik',
                  'İzinsiz paylaşım / gizlilik',
                  'Taciz veya zorbalık',
                  'Spam / alakasız içerik',
                  'Diğer',
                ]
                    .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                    .toList(),
                onChanged: (value) => setLocal(() => reason = value ?? reason),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Bildir'),
            ),
          ],
        ),
      ),
    );
    if (submit != true || !mounted) return;
    try {
      await onReport(reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bildirim alındı. Teşekkürler.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    _controller.removeListener(_handleVideoState);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final body = FutureBuilder<void>(
      future: _initialized,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 240,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return const SizedBox(
            height: 180,
            child: Center(child: Text('Video açılamadı.')),
          );
        }

        final ratio = _controller.value.aspectRatio == 0
            ? 16 / 9
            : _controller.value.aspectRatio;

        return Center(
          child: AspectRatio(
            aspectRatio: ratio,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _togglePlayback,
              child: ColoredBox(
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    VideoPlayer(_controller),
                    AnimatedOpacity(
                      opacity: _showControls ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: IgnorePointer(
                        ignoring: !_showControls,
                        child: ValueListenableBuilder<VideoPlayerValue>(
                          valueListenable: _controller,
                          builder: (context, value, _) {
                            final ended = value.isInitialized &&
                                value.duration > Duration.zero &&
                                value.position >=
                                    value.duration -
                                        const Duration(milliseconds: 150);
                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                const DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color(0x33000000),
                                        Color(0x05000000),
                                        Color(0x66000000),
                                      ],
                                    ),
                                  ),
                                ),
                                Center(
                                  child: Container(
                                    width: 66,
                                    height: 66,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(.48),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      ended
                                          ? Icons.replay_rounded
                                          : value.isPlaying
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                      size: 40,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 12,
                                  right: 12,
                                  bottom: 8,
                                  child: VideoProgressIndicator(
                                    _controller,
                                    allowScrubbing: true,
                                    colors: const VideoProgressColors(
                                      playedColor: Colors.white,
                                      bufferedColor: Color(0x88FFFFFF),
                                      backgroundColor: Color(0x55FFFFFF),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    if (compact) {
      return Dialog.fullscreen(
        child: SafeArea(
          child: Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: Text(widget.title),
              actions: [
                if (widget.onReport != null)
                  IconButton(
                    tooltip: 'Videoyu bildir',
                    onPressed: _reportVideo,
                    icon: const Icon(Icons.flag_outlined),
                  ),
                if (widget.onBlockUploader != null)
                  IconButton(
                    tooltip: 'Yükleyeni engelle',
                    onPressed: _blockUploader,
                    icon: const Icon(Icons.block_outlined),
                  ),
              ],
            ),
            body: Center(child: body),
          ),
        ),
      );
    }

    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      content: SizedBox(width: 680, child: body),
      actions: [
        if (widget.onReport != null)
          TextButton.icon(
            onPressed: _reportVideo,
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Bildir'),
          ),
        if (widget.onBlockUploader != null)
          TextButton.icon(
            onPressed: _blockUploader,
            icon: const Icon(Icons.block_outlined),
            label: const Text('Yükleyeni engelle'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
      ],
    );
  }
}
