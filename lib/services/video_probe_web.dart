import 'package:video_player/video_player.dart';

Future<Duration> probeVideoDuration(String path) async {
  final controller = VideoPlayerController.networkUrl(Uri.parse(path));
  try {
    await controller.initialize();
    return controller.value.duration;
  } finally {
    await controller.dispose();
  }
}
