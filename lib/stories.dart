import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'config.dart';
import 'chat.dart' show timeAgoShort;

const _accent = Color(0xFF7C4DFF);
const _accent2 = Color(0xFFFF4D8D);

/// একজন ইউজারের সব চালু স্টোরি।
class StoryGroup {
  final String userId;
  final Map<String, dynamic>? profile;
  final List<Map<String, dynamic>> stories;
  final Set<String> seenIds;
  StoryGroup({
    required this.userId,
    required this.profile,
    required this.stories,
    required this.seenIds,
  });

  bool get allSeen => stories.every((s) => seenIds.contains(s['id'].toString()));
  String get name => (profile?['username'] ?? 'user').toString();
  String get label {
    final d = (profile?['display_name'] ?? '').toString();
    return d.isNotEmpty ? d : name;
  }

  String? get avatar => profile?['avatar_url'] as String?;
  String get latest =>
      (stories.isEmpty ? '' : stories.last['created_at'] ?? '').toString();
}

/// ২৪ ঘণ্টার মধ্যের সবার স্টোরি এনে ইউজার ধরে সাজায়।
Future<List<StoryGroup>> loadStoryGroups() async {
  final me = supabase.auth.currentUser!.id;
  final nowIso = DateTime.now().toUtc().toIso8601String();
  final rows = await supabase
      .from('stories')
      .select()
      .gt('expires_at', nowIso)
      .order('created_at', ascending: true);
  final list = List<Map<String, dynamic>>.from(rows);
  if (list.isEmpty) return [];

  final ids = list.map((s) => s['id'].toString()).toList();
  final seen = <String>{};
  try {
    final v = await supabase
        .from('story_views')
        .select('story_id')
        .eq('viewer_id', me)
        .inFilter('story_id', ids);
    for (final r in List<Map<String, dynamic>>.from(v)) {
      seen.add(r['story_id'].toString());
    }
  } catch (_) {}

  final uids = list.map((s) => s['user_id'].toString()).toSet().toList();
  final profs = <String, Map<String, dynamic>>{};
  try {
    final p = await supabase.from('profiles').select().inFilter('id', uids);
    for (final r in List<Map<String, dynamic>>.from(p)) {
      profs[r['id'].toString()] = r;
    }
  } catch (_) {}

  final byUser = <String, List<Map<String, dynamic>>>{};
  for (final s in list) {
    byUser.putIfAbsent(s['user_id'].toString(), () => []).add(s);
  }
  final groups = byUser.entries
      .map((e) => StoryGroup(
            userId: e.key,
            profile: profs[e.key],
            stories: e.value,
            seenIds: seen,
          ))
      .toList();
  groups.sort((a, b) {
    if (a.userId == me) return -1;
    if (b.userId == me) return 1;
    if (a.allSeen != b.allSeen) return a.allSeen ? 1 : -1;
    return b.latest.compareTo(a.latest);
  });
  return groups;
}

// =====================================================================
// স্টোরি দেখার স্ক্রিন
// =====================================================================

class StoryViewer extends StatefulWidget {
  final List<StoryGroup> groups;
  final int initialIndex;
  const StoryViewer(
      {super.key, required this.groups, required this.initialIndex});

  @override
  State<StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends State<StoryViewer> {
  late final PageController _pc =
      PageController(initialPage: widget.initialIndex);
  late int _page = widget.initialIndex;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _nextGroup() {
    if (_page < widget.groups.length - 1) {
      _pc.nextPage(
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    } else {
      Navigator.pop(context);
    }
  }

  void _prevGroup() {
    _pc.previousPage(
        duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _pc,
        itemCount: widget.groups.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (context, i) => _StoryPage(
          key: ValueKey(widget.groups[i].userId),
          group: widget.groups[i],
          active: i == _page,
          onNextGroup: _nextGroup,
          onPrevGroup: i == 0 ? null : _prevGroup,
          onClose: () => Navigator.pop(context),
        ),
      ),
    );
  }
}

class _StoryPage extends StatefulWidget {
  final StoryGroup group;
  final bool active;
  final VoidCallback onNextGroup;
  final VoidCallback? onPrevGroup;
  final VoidCallback onClose;
  const _StoryPage({
    super.key,
    required this.group,
    required this.active,
    required this.onNextGroup,
    required this.onPrevGroup,
    required this.onClose,
  });

  @override
  State<_StoryPage> createState() => _StoryPageState();
}

class _StoryPageState extends State<_StoryPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _next();
    });
  VideoPlayerController? _vc;
  int _idx = 0;
  int _viewCount = 0;
  bool _held = false;
  int _token = 0;
  late final String _me;

  bool get _isMine => widget.group.userId == _me;
  Map<String, dynamic> get _story => widget.group.stories[_idx];

  @override
  void initState() {
    super.initState();
    _me = supabase.auth.currentUser!.id;
    final first = widget.group.stories
        .indexWhere((s) => !widget.group.seenIds.contains(s['id'].toString()));
    _idx = first < 0 ? 0 : first;
    if (widget.active) _start();
  }

  @override
  void didUpdateWidget(covariant _StoryPage old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      _start();
    } else if (!widget.active && old.active) {
      _anim.stop();
      _vc?.pause();
    }
  }

  @override
  void dispose() {
    _token++;
    _anim.dispose();
    _vc?.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _start() async {
    final token = ++_token;
    _anim.stop();
    _anim.value = 0;
    final old = _vc;
    _vc = null;
    if (mounted) setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());

    final s = _story;
    _markSeen(s);
    if (_isMine) _loadViews(s);

    if (s['media_type'] == 'video') {
      final c =
          VideoPlayerController.networkUrl(Uri.parse(s['media_url'] as String));
      try {
        await c.initialize();
      } catch (_) {
        await c.dispose();
        if (mounted && token == _token) _next();
        return;
      }
      if (!mounted || token != _token || !widget.active) {
        await c.dispose();
        return;
      }
      var d = c.value.duration;
      if (d.inSeconds > 60) d = const Duration(seconds: 60);
      if (d.inMilliseconds < 1000) d = const Duration(seconds: 1);
      _anim.duration = d;
      setState(() => _vc = c);
      await c.setLooping(false);
      if (!_held) {
        c.play();
        _anim.forward(from: 0);
      }
    } else {
      _anim.duration = const Duration(seconds: 5);
      if (!_held) _anim.forward(from: 0);
    }
  }

  void _markSeen(Map<String, dynamic> s) {
    final id = s['id'].toString();
    if (widget.group.seenIds.contains(id)) return;
    widget.group.seenIds.add(id);
    if (_isMine) return;
    supabase
        .from('story_views')
        .upsert({'story_id': id, 'viewer_id': _me},
            onConflict: 'story_id,viewer_id', ignoreDuplicates: true)
        .catchError((_) {});
  }

  Future<void> _loadViews(Map<String, dynamic> s) async {
    try {
      final r = await supabase
          .from('story_views')
          .select('viewer_id')
          .eq('story_id', s['id']);
      if (mounted) setState(() => _viewCount = (r as List).length);
    } catch (_) {}
  }

  void _next() {
    if (!mounted) return;
    if (_idx < widget.group.stories.length - 1) {
      setState(() => _idx++);
      _start();
    } else {
      widget.onNextGroup();
    }
  }

  void _prev() {
    if (_idx > 0) {
      setState(() => _idx--);
      _start();
    } else if (widget.onPrevGroup != null) {
      widget.onPrevGroup!();
    } else {
      _start();
    }
  }

  void _hold() {
    _held = true;
    _anim.stop();
    _vc?.pause();
  }

  void _release() {
    _held = false;
    if (_anim.duration != null) _anim.forward();
    _vc?.play();
  }

  Future<void> _delete() async {
    _hold();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('স্টোরি মুছবেন?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('না')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok != true) {
      _release();
      return;
    }
    try {
      await supabase.from('stories').delete().eq('id', _story['id']);
      widget.group.stories.removeAt(_idx);
      if (widget.group.stories.isEmpty) {
        widget.onClose();
        return;
      }
      if (_idx >= widget.group.stories.length) {
        _idx = widget.group.stories.length - 1;
      }
      _held = false;
      setState(() {});
      _start();
    } catch (e) {
      _snack('মোছা যায়নি: $e');
      _release();
    }
  }

  Widget _media(Map<String, dynamic> s) {
    final url = s['media_url'] as String;
    if (s['media_type'] == 'video') {
      final c = _vc;
      if (c == null || !c.value.isInitialized) {
        return const Center(child: CircularProgressIndicator());
      }
      return Center(
        child: AspectRatio(
          aspectRatio: c.value.aspectRatio,
          child: VideoPlayer(c),
        ),
      );
    }
    return Image.network(
      url,
      fit: BoxFit.contain,
      width: double.infinity,
      height: double.infinity,
      loadingBuilder: (context, child, p) =>
          p == null ? child : const Center(child: CircularProgressIndicator()),
      errorBuilder: (_, __, ___) => const Center(
        child: Icon(Icons.broken_image, color: Colors.white38, size: 48),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stories = widget.group.stories;
    if (stories.isEmpty) return const SizedBox.shrink();
    final s = stories[_idx];
    final caption = (s['caption'] ?? '').toString();
    final g = widget.group;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final w = MediaQuery.of(context).size.width;
        if (d.globalPosition.dx < w / 3) {
          _prev();
        } else {
          _next();
        }
      },
      onLongPressStart: (_) => _hold(),
      onLongPressEnd: (_) => _release(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(color: Colors.black),
          _media(s),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 140,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black54, Colors.transparent],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      for (var i = 0; i < stories.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: i == _idx
                                  ? AnimatedBuilder(
                                      animation: _anim,
                                      builder: (_, __) =>
                                          LinearProgressIndicator(
                                        value: _anim.value,
                                        minHeight: 3,
                                        color: Colors.white,
                                        backgroundColor: Colors.white30,
                                      ),
                                    )
                                  : LinearProgressIndicator(
                                      value: i < _idx ? 1 : 0,
                                      minHeight: 3,
                                      color: Colors.white,
                                      backgroundColor: Colors.white30,
                                    ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 0),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.grey.shade800,
                        backgroundImage:
                            g.avatar != null ? NetworkImage(g.avatar!) : null,
                        child: g.avatar == null
                            ? Text(g.name[0].toUpperCase())
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Text('@${g.name}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      Text(timeAgoShort(s['created_at'] as String?),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12)),
                      const Spacer(),
                      if (_isMine)
                        IconButton(
                          onPressed: _delete,
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.white),
                        ),
                      IconButton(
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (caption.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(caption,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15)),
                  ),
                if (_isMine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.visibility,
                            color: Colors.white70, size: 18),
                        const SizedBox(width: 6),
                        Text('$_viewCount জন দেখেছে',
                            style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================================
// স্টোরি বানানোর স্ক্রিন (সবাই দিতে পারবে)
// =====================================================================

class CreateStoryScreen extends StatefulWidget {
  const CreateStoryScreen({super.key});

  @override
  State<CreateStoryScreen> createState() => _CreateStoryScreenState();
}

class _CreateStoryScreenState extends State<CreateStoryScreen> {
  static const _maxBytes = 30 * 1024 * 1024;
  final _caption = TextEditingController();
  XFile? _file;
  bool _isVideo = false;
  VideoPlayerController? _vc;
  bool _busy = false;

  @override
  void dispose() {
    _vc?.dispose();
    _caption.dispose();
    super.dispose();
  }

  void _msg(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  void _clearVideo() {
    final old = _vc;
    _vc = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  Future<void> _pickImage(ImageSource src) async {
    final f = await ImagePicker()
        .pickImage(source: src, maxWidth: 1440, imageQuality: 85);
    if (f == null) return;
    _clearVideo();
    setState(() {
      _file = f;
      _isVideo = false;
    });
  }

  Future<void> _pickVideo(ImageSource src) async {
    final f = await ImagePicker()
        .pickVideo(source: src, maxDuration: const Duration(seconds: 30));
    if (f == null) return;
    final c = VideoPlayerController.file(File(f.path));
    try {
      await c.initialize();
    } catch (_) {
      await c.dispose();
      _msg('ভিডিওটা চালানো যাচ্ছে না');
      return;
    }
    if (c.value.duration.inSeconds > 31) {
      await c.dispose();
      _msg('স্টোরির ভিডিও সর্বোচ্চ ৩০ সেকেন্ড');
      return;
    }
    await c.setLooping(true);
    _clearVideo();
    if (!mounted) {
      await c.dispose();
      return;
    }
    setState(() {
      _vc = c;
      _file = f;
      _isVideo = true;
    });
    c.play();
  }

  Future<void> _post() async {
    final f = _file;
    if (f == null) return;
    final size = await f.length();
    if (size > _maxBytes) {
      _msg('ফাইলটা ৩০ MB-এর বেশি। ছোট কিছু বেছে নিন');
      return;
    }
    setState(() => _busy = true);
    try {
      final uid = supabase.auth.currentUser!.id;
      final ts = DateTime.now().millisecondsSinceEpoch;
      final lower = f.path.toLowerCase();
      String ext;
      String ctype;
      if (_isVideo) {
        ext = 'mp4';
        ctype = 'video/mp4';
      } else if (lower.endsWith('.png')) {
        ext = 'png';
        ctype = 'image/png';
      } else {
        ext = 'jpg';
        ctype = 'image/jpeg';
      }
      final path = '$uid/$ts.$ext';
      await supabase.storage.from('stories').upload(
            path,
            File(f.path),
            fileOptions: FileOptions(contentType: ctype),
          );
      final url = supabase.storage.from('stories').getPublicUrl(path);
      await supabase.from('stories').insert({
        'user_id': uid,
        'media_url': url,
        'media_type': _isVideo ? 'video' : 'image',
        'caption': _caption.text.trim(),
      });
      if (!mounted) return;
      Navigator.pop(context, true);
      return;
    } catch (e) {
      _msg('স্টোরি দেওয়া যায়নি: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _srcButton(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: _busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white10,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(height: 4),
              Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vc = _vc;
    final f = _file;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('নতুন স্টোরি'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Container(
                width: 220,
                height: 340,
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white12),
                  boxShadow: [
                    BoxShadow(
                        color: _accent.withAlpha(80),
                        blurRadius: 24,
                        offset: const Offset(0, 10)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: f == null
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.auto_stories,
                                  size: 44, color: Colors.white38),
                              SizedBox(height: 8),
                              Text('ছবি বা ভিডিও বেছে নিন',
                                  style: TextStyle(color: Colors.white54)),
                            ],
                          ),
                        )
                      : _isVideo
                          ? (vc != null && vc.value.isInitialized
                              ? FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: vc.value.size.width,
                                    height: vc.value.size.height,
                                    child: VideoPlayer(vc),
                                  ),
                                )
                              : const Center(
                                  child: CircularProgressIndicator()))
                          : Image.file(File(f.path), fit: BoxFit.cover),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _srcButton(Icons.photo_camera, 'ক্যামেরা\nছবি',
                    () => _pickImage(ImageSource.camera)),
                const SizedBox(width: 8),
                _srcButton(Icons.videocam, 'ক্যামেরা\nভিডিও',
                    () => _pickVideo(ImageSource.camera)),
                const SizedBox(width: 8),
                _srcButton(Icons.photo_library, 'গ্যালারি\nছবি',
                    () => _pickImage(ImageSource.gallery)),
                const SizedBox(width: 8),
                _srcButton(Icons.video_library, 'গ্যালারি\nভিডিও',
                    () => _pickVideo(ImageSource.gallery)),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _caption,
              maxLength: 120,
              enabled: !_busy,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'লেখা (ঐচ্ছিক)',
                labelStyle: const TextStyle(color: Colors.white60),
                counterStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.white10,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 8),
            Opacity(
              opacity: (f == null || _busy) ? 0.45 : 1,
              child: GestureDetector(
                onTap: (f == null || _busy) ? null : _post,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient:
                        const LinearGradient(colors: [_accent, _accent2]),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                          color: _accent.withAlpha(110),
                          blurRadius: 16,
                          offset: const Offset(0, 8)),
                    ],
                  ),
                  child: Text(_busy ? 'আপলোড হচ্ছে...' : 'স্টোরিতে দিন',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text('স্টোরি ২৪ ঘণ্টা থাকবে। সর্বোচ্চ ৩০ সেকেন্ড ও ৩০ MB।',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white38, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
