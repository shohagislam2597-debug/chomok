import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// ভিডিওর প্রথম ফ্রেম থাম্বনেইল হিসেবে দেখায় (নতুন প্যাকেজ ছাড়াই)।
class VideoThumb extends StatefulWidget {
  final String url;
  const VideoThumb({super.key, required this.url});

  @override
  State<VideoThumb> createState() => _VideoThumbState();
}

class _VideoThumbState extends State<VideoThumb> {
  VideoPlayerController? _c;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    final c = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _c = c;
    c.initialize().then((_) async {
      await c.setVolume(0);
      await c.seekTo(const Duration(milliseconds: 300));
      if (mounted) setState(() => _ready = true);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (!_ready || c == null || !c.value.isInitialized) {
      return Container(
        color: Colors.grey.shade900,
        child: const Center(
          child: Icon(Icons.play_circle_outline, color: Colors.white24),
        ),
      );
    }
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: c.value.size.width,
          height: c.value.size.height,
          child: VideoPlayer(c),
        ),
      ),
    );
  }
}
