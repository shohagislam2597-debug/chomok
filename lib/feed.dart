import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'config.dart';
import 'profile.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  List<Map<String, dynamic>> _videos = [];
  bool _loading = true;
  String? _error;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await supabase
          .from('videos')
          .select(videoSelect)
          .order('created_at', ascending: false)
          .limit(30);
      _videos = List<Map<String, dynamic>>.from(data);
      _page = 0;
    } catch (e) {
            _error = 'ভিডিও লোড করা যায়নি\n$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(child: Text(_error!));
    } else if (_videos.isEmpty) {
      body = const Center(
          child: Text('এখনো কোনো ভিডিও নেই।\nপ্রথম ভিডিওটা আপনিই আপলোড করুন!',
              textAlign: TextAlign.center));
    } else {
      body = PageView.builder(
        scrollDirection: Axis.vertical,
        itemCount: _videos.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (context, i) => VideoCard(
          key: ValueKey(_videos[i]['id']),
          video: _videos[i],
          active: i == _page,
        ),
      );
    }
    return Stack(
      children: [
        Positioned.fill(child: body),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Chomok',
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.pinkAccent)),
                IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class VideoCard extends StatefulWidget {
  final Map<String, dynamic> video;
  final bool active;
  const VideoCard({super.key, required this.video, required this.active});

  @override
  State<VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<VideoCard> {
  late final VideoPlayerController _c;
  bool _ready = false;
  late bool _liked;
  late int _likes;
  late int _comments;

  @override
  void initState() {
    super.initState();
    final likes = (widget.video['likes'] as List?) ?? [];
    final me = supabase.auth.currentUser?.id;
    _likes = likes.length;
    _liked = likes.any((l) => l['user_id'] == me);
    _comments = ((widget.video['comments'] as List?) ?? []).length;
    _c = VideoPlayerController.networkUrl(
        Uri.parse(widget.video['video_url'] as String));
    _c.setLooping(true);
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.active) _c.play();
    }).catchError((_) {});
  }

  @override
  void didUpdateWidget(covariant VideoCard old) {
    super.didUpdateWidget(old);
    if (widget.active != old.active && _ready) {
      widget.active ? _c.play() : _c.pause();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _toggleLike() async {
    final me = supabase.auth.currentUser!.id;
    final id = widget.video['id'];
    setState(() {
      _liked = !_liked;
      _likes += _liked ? 1 : -1;
    });
    try {
      if (_liked) {
        await supabase.from('likes').insert({'user_id': me, 'video_id': id});
      } else {
        await supabase
            .from('likes')
            .delete()
            .eq('user_id', me)
            .eq('video_id', id);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _liked = !_liked;
          _likes += _liked ? 1 : -1;
        });
      }
    }
  }

  void _openComments() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CommentsSheet(
        videoId: widget.video['id'] as String,
        onAdded: () {
          if (mounted) setState(() => _comments++);
        },
      ),
    );
  }

  Widget _btn(IconData icon, String label, VoidCallback onTap, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Icon(icon, size: 34, color: color ?? Colors.white),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final username =
        (widget.video['profiles'] as Map?)?['username'] ?? 'user';
    final caption = (widget.video['caption'] ?? '') as String;
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onTap: () {
              if (!_ready) return;
              setState(() => _c.value.isPlaying ? _c.pause() : _c.play());
            },
            child: _ready
                ? FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _c.value.size.width,
                      height: _c.value.size.height,
                      child: VideoPlayer(_c),
                    ),
                  )
                : const Center(child: CircularProgressIndicator()),
          ),
          if (_ready && !_c.value.isPlaying)
            const Center(
                child: Icon(Icons.play_arrow, size: 80, color: Colors.white54)),
          Positioned(
            right: 12,
            bottom: 40,
            child: Column(
              children: [
                _btn(Icons.favorite, '$_likes', _toggleLike,
                    color: _liked ? Colors.redAccent : Colors.white),
                _btn(Icons.comment, '$_comments', _openComments),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 90,
            bottom: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProfileScreen(
                          userId: widget.video['user_id'] as String),
                    ),
                  ),
                  child: Text('@$username',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                ),
                if (caption.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(caption),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentsSheet extends StatefulWidget {
  final String videoId;
  final VoidCallback onAdded;
  const _CommentsSheet({required this.videoId, required this.onAdded});

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  final _ctrl = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase
          .from('comments')
          .select('body, created_at, profiles(username)')
          .eq('video_id', widget.videoId)
          .order('created_at', ascending: false);
      _items = List<Map<String, dynamic>>.from(data);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    _ctrl.clear();
    try {
      await supabase.from('comments').insert({
        'video_id': widget.videoId,
        'user_id': supabase.auth.currentUser!.id,
        'body': text,
      });
      widget.onAdded();
      await _load();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: 420,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('মন্তব্য',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _items.isEmpty
                      ? const Center(child: Text('এখনো কোনো মন্তব্য নেই'))
                      : ListView.builder(
                          itemCount: _items.length,
                          itemBuilder: (_, i) {
                            final c = _items[i];
                            final name =
                                (c['profiles'] as Map?)?['username'] ?? 'user';
                            return ListTile(
                              dense: true,
                              title: Text('@$name',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(c['body'] as String),
                            );
                          },
                        ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      decoration:
                          const InputDecoration(hintText: 'মন্তব্য লিখুন...'),
                    ),
                  ),
                  IconButton(onPressed: _send, icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
