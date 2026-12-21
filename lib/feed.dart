import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'config.dart';
import 'profile.dart';
import 'search.dart';
import 'blocked.dart';
import 'comments.dart';

const feedSelect =
    '*, profiles!user_id(username, avatar_url), likes(user_id), comments(id), bookmarks(user_id), shares(id)';

const List<Shadow> _shadow = [Shadow(blurRadius: 6, color: Colors.black87)];

String _fmt(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return '$n';
}

class FeedScreen extends StatefulWidget {
  final bool friendsOnly;
  const FeedScreen({super.key, required this.friendsOnly});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  static const _tabs = ['STEM', 'Community', 'Following', 'For You'];
  int _tab = 3;
  List<Map<String, dynamic>> _videos = [];
  bool _loading = true;
  String? _error;
  String _empty = '';
  int _page = 0;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<String>> _ids(String col, String whereCol, String me) async {
    final r = await supabase.from('follows').select(col).eq(whereCol, me);
    return (r as List).map((e) => e[col] as String).toList();
  }

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
      _page = 0;
    });
    List<Map<String, dynamic>> result = [];
    String? err;
    String emptyMsg = 'এখনো কোনো ভিডিও নেই।\nপ্রথম ভিডিওটা আপনিই আপলোড করুন!';
    try {
      final me = supabase.auth.currentUser!.id;
      List<String>? ids;
      String? category;
      if (widget.friendsOnly) {
        final following = await _ids('following_id', 'follower_id', me);
        final followers = await _ids('follower_id', 'following_id', me);
        ids = following.where((id) => followers.contains(id)).toList();
        emptyMsg =
            'কোনো বন্ধু নেই।\nপরস্পর ফলো করলে বন্ধুদের ভিডিও এখানে দেখা যাবে।';
      } else if (_tab == 2) {
        ids = await _ids('following_id', 'follower_id', me);
        emptyMsg = 'আপনি এখনো কাউকে ফলো করেননি।';
      } else if (_tab == 0) {
        category = 'stem';
      } else if (_tab == 1) {
        category = 'community';
      }
      final blocked = await getBlockedEitherWayIds();
      if (ids != null) ids = ids.where((id) => !blocked.contains(id)).toList();
      if (ids == null || ids.isNotEmpty) {
        var done = false;
        try {
          // অ্যালগরিদম: Supabase-এর get_feed স্কোর দিয়ে সাজিয়ে দেয়
          final rank = await supabase.rpc('get_feed', params: {
            'p_category': category,
            'p_following_only': widget.friendsOnly || _tab == 2,
            'p_limit': 40,
            'p_offset': 0,
          });
          final order = (rank as List)
              .map((r) => r['feed_video_id'].toString())
              .toList();
          if (order.isNotEmpty) {
            var q = supabase
                .from('videos')
                .select(feedSelect)
                .inFilter('id', order);
            if (ids != null) q = q.inFilter('user_id', ids);
            final data = await q;
            final byId = <String, Map<String, dynamic>>{
              for (final v in (data as List))
                v['id'].toString(): Map<String, dynamic>.from(v as Map),
            };
            result = [
              for (final id in order)
                if (byId.containsKey(id) &&
                    !blocked.contains(byId[id]!['user_id']))
                  byId[id]!,
            ];
          }
          done = true;
        } catch (_) {}
        if (!done) {
          // get_feed না থাকলে আগের পদ্ধতি (নতুন থেকে পুরোনো)
          var q = supabase.from('videos').select(feedSelect);
          if (category != null) q = q.eq('category', category);
          if (ids != null) q = q.inFilter('user_id', ids);
          if (blocked.isNotEmpty) {
            q = q.not('user_id', 'in', '(${blocked.join(',')})');
          }
          final data = await q.order('created_at', ascending: false).limit(30);
          result = List<Map<String, dynamic>>.from(data);
        }
      }
    } catch (e) {
      err = 'ভিডিও লোড করা যায়নি\n$e';
    }
    if (!mounted || gen != _gen) return;
    setState(() {
      _videos = result;
      _error = err;
      _empty = emptyMsg;
      _loading = false;
    });
  }

  Widget _topBar() {
    final style = const TextStyle(fontSize: 17, shadows: _shadow);
    Widget center;
    if (widget.friendsOnly) {
      center = const Text('Friends',
          style: TextStyle(
              fontSize: 17, fontWeight: FontWeight.bold, shadows: _shadow));
    } else {
      center = FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            for (int i = 0; i < _tabs.length; i++)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_tab != i) {
                    setState(() => _tab = i);
                    _load();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _tabs[i],
                        style: style.copyWith(
                          color: _tab == i ? Colors.white : Colors.white70,
                          fontWeight:
                              _tab == i ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: 3,
                        width: 26,
                        color: _tab == i ? Colors.white : Colors.transparent,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Row(
      children: [
        const SizedBox(width: 6),
        Expanded(child: Center(child: center)),
        IconButton(
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const SearchScreen())),
          icon: const Icon(Icons.search, size: 28, shadows: _shadow),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!, textAlign: TextAlign.center)));
    } else if (_videos.isEmpty) {
      body = Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_empty, textAlign: TextAlign.center)));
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
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: body),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(bottom: false, child: _topBar()),
        ),
      ],
    );
  }
}

/// সব চলতি ভিডিও থামায় (যেমন প্রোফাইল খোলার সময়)।
void pauseAllVideos() {
  for (final v in _VideoCardState._stack) {
    if (v.mounted && v._ready) v._pause();
  }
}

/// সামনের স্ক্রিনের সবচেয়ে ওপরের সক্রিয় ভিডিওটা আবার চালায়।
void resumeTopVideo() {
  for (final v in _VideoCardState._stack.reversed) {
    if (!v.mounted || !v._ready || !v.widget.active) continue;
    bool current = false;
    try {
      current = ModalRoute.of(v.context)?.isCurrent ?? false;
    } catch (_) {}
    if (current) {
      v._claim();
      return;
    }
  }
}

/// প্রোফাইল থেকে ভিডিও খুললে ওপর-নিচে সোয়াইপ করে পরের/আগের ভিডিও দেখা যায়।
class VideoPager extends StatefulWidget {
  final List<Map<String, dynamic>> videos;
  final int initialIndex;
  const VideoPager({super.key, required this.videos, required this.initialIndex});

  @override
  State<VideoPager> createState() => _VideoPagerState();
}

class _VideoPagerState extends State<VideoPager> {
  late final PageController _pc = PageController(initialPage: widget.initialIndex);
  late int _page = widget.initialIndex;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: PageView.builder(
        controller: _pc,
        scrollDirection: Axis.vertical,
        itemCount: widget.videos.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (context, i) => VideoCard(
          key: ValueKey(widget.videos[i]['id']),
          video: widget.videos[i],
          active: i == _page,
        ),
      ),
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

class _VideoCardState extends State<VideoCard>
    with SingleTickerProviderStateMixin {
  late final VideoPlayerController _c;
  late final AnimationController _disc;
  late final String _me;
  late final String _creatorId;
  bool _ready = false;
  bool _liked = false;
  bool _saved = false;
  bool _following = false;
  bool _expanded = false;
  int _likes = 0;
  int _comments = 0;
  int _saves = 0;
  int _shares = 0;

  List _list(String k) => (widget.video[k] as List?) ?? [];

  @override
  void initState() {
    super.initState();
    _me = supabase.auth.currentUser!.id;
    _creatorId = widget.video['user_id'] as String;
    final likes = _list('likes');
    _likes = likes.length;
    _liked = likes.any((l) => l['user_id'] == _me);
    _comments = _list('comments').length;
    final bm = _list('bookmarks');
    _saves = bm.length;
    _saved = bm.any((b) => b['user_id'] == _me);
    _shares = _list('shares').length;
    _disc = AnimationController(vsync: this, duration: const Duration(seconds: 6))
      ..repeat();
    _c = VideoPlayerController.networkUrl(
        Uri.parse(widget.video['video_url'] as String));
    _c.setLooping(true);
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.active) {
        _claim();
        _countView();
      }
    }).catchError((_) {});
    _loadFollow();
  }

  bool _viewCounted = false;
  void _countView() {
    if (_viewCounted) return;
    _viewCounted = true;
    supabase
        .rpc('increment_views', params: {'vid': widget.video['id'].toString()})
        .then((_) {})
        .catchError((e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ভিউ গোনা যায়নি: $e')));
    });
  }

  @override
  void didUpdateWidget(covariant VideoCard old) {
    super.didUpdateWidget(old);
    if (widget.active != old.active && _ready) {
      if (widget.active) {
        _claim();
        _countView();
      } else {
        _pause();
        _flushWatch();
      }
    }
  }

  // একসাথে একটাই ভিডিও চলবে: নতুন ভিডিও চললে বাকিগুলো থামে।
  static final List<_VideoCardState> _stack = [];

  void _claim() {
    for (final o in _stack) {
      if (o != this && o.mounted && o._ready) o._pause();
    }
    _stack.remove(this);
    _stack.add(this);
    _since ??= DateTime.now();
    _c.play();
  }

  // ---- কতক্ষণ দেখা হলো তার হিসাব (অ্যালগরিদমের জন্য) ----
  DateTime? _since;
  int _watchMs = 0;

  void _stopWatch() {
    final s = _since;
    if (s != null) {
      _watchMs += DateTime.now().difference(s).inMilliseconds;
      _since = null;
    }
  }

  void _pause() {
    _c.pause();
    _stopWatch();
  }

  void _flushWatch() {
    _stopWatch();
    if (_watchMs < 500) return;
    final ms = _watchMs;
    _watchMs = 0;
    final dur = _ready ? _c.value.duration.inMilliseconds : 0;
    final done = dur > 0 && ms >= dur * 0.9;
    supabase.rpc('record_watch', params: {
      'vid': widget.video['id'].toString(),
      'ms': ms,
      'done': done,
    }).then((_) {}).catchError((_) {});
  }

  @override
  void dispose() {
    _flushWatch();
    _stack.remove(this);
    _disc.dispose();
    _c.dispose();
    super.dispose();
    // এই কার্ড বন্ধ হলে নিচের স্ক্রিনের ভিডিও (যদি সেটাই সামনে থাকে) আবার চলবে
    WidgetsBinding.instance.addPostFrameCallback((_) => resumeTopVideo());
  }

  Future<void> _loadFollow() async {
    if (_creatorId == _me) return;
    try {
      final r = await supabase
          .from('follows')
          .select('follower_id')
          .eq('follower_id', _me)
          .eq('following_id', _creatorId);
      if (mounted) setState(() => _following = (r as List).isNotEmpty);
    } catch (_) {}
  }

  Future<void> _follow() async {
    setState(() => _following = true);
    try {
      await supabase
          .from('follows')
          .insert({'follower_id': _me, 'following_id': _creatorId});
    } catch (_) {
      if (mounted) setState(() => _following = false);
    }
  }

  Future<void> _toggleLike() async {
    final id = widget.video['id'];
    setState(() {
      _liked = !_liked;
      _likes += _liked ? 1 : -1;
    });
    try {
      if (_liked) {
        await supabase.from('likes').insert({'user_id': _me, 'video_id': id});
      } else {
        await supabase
            .from('likes')
            .delete()
            .eq('user_id', _me)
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

  Future<void> _toggleSave() async {
    final id = widget.video['id'];
    setState(() {
      _saved = !_saved;
      _saves += _saved ? 1 : -1;
    });
    try {
      if (_saved) {
        await supabase
            .from('bookmarks')
            .insert({'user_id': _me, 'video_id': id});
      } else {
        await supabase
            .from('bookmarks')
            .delete()
            .eq('user_id', _me)
            .eq('video_id', id);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saved = !_saved;
          _saves += _saved ? 1 : -1;
        });
      }
    }
  }

  Future<void> _share() async {
    try {
      await Share.share(
          'Chomok-এ এই ভিডিওটা দেখুন: ${widget.video['video_url']}');
      await supabase
          .from('shares')
          .insert({'video_id': widget.video['id'], 'user_id': _me});
      if (mounted) setState(() => _shares++);
    } catch (_) {}
  }

  void _openComments() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => CommentsSheet(
        videoId: widget.video['id'] as String,
        videoOwnerId: _creatorId,
        onAdded: () {
          if (mounted) setState(() => _comments++);
        },
      ),
    );
  }

  Future<void> _openProfile() async {
    _pause();
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => ProfileScreen(userId: _creatorId)));
    if (mounted && widget.active && _ready) _claim();
  }

  void _openFull() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FullScreenPlayer(controller: _c)),
    );
  }

  Future<void> _translate(String text) async {
    final url = Uri.parse(
        'https://translate.google.com/?sl=auto&tl=bn&text=${Uri.encodeComponent(text)}&op=translate');
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Widget _action(Widget icon, String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    shadows: _shadow)),
          ],
        ),
      ),
    );
  }

  Widget _ic(IconData i, {Color color = Colors.white}) =>
      Icon(i, size: 36, color: color, shadows: _shadow);

  Widget _avatar(String username) {
    final initial = username.isEmpty ? '?' : username[0].toUpperCase();
    final avatarUrl =
        (widget.video['profiles'] as Map?)?['avatar_url'] as String?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          GestureDetector(
            onTap: _openProfile,
            child: CircleAvatar(
              radius: 26,
              backgroundColor: Colors.white,
              child: CircleAvatar(
                radius: 24,
                backgroundColor: Colors.grey.shade800,
                backgroundImage:
                    avatarUrl != null ? NetworkImage(avatarUrl) : null,
                child: avatarUrl == null
                    ? Text(initial,
                        style:
                            const TextStyle(fontSize: 20, color: Colors.white))
                    : null,
              ),
            ),
          ),
          if (_creatorId != _me && !_following)
            Positioned(
              bottom: -10,
              child: GestureDetector(
                onTap: _follow,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                      color: Color(0xFFFE2C55), shape: BoxShape.circle),
                  child: const Icon(Icons.add, size: 16, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _discWidget(String username) {
    final initial = username.isEmpty ? '?' : username[0].toUpperCase();
    final avatarUrl =
        (widget.video['profiles'] as Map?)?['avatar_url'] as String?;
    return RotationTransition(
      turns: _disc,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF222222),
          border: Border.all(color: Colors.white24, width: 8),
        ),
        child: Center(
          child: CircleAvatar(
            radius: 11,
            backgroundColor: Colors.pinkAccent,
            backgroundImage:
                avatarUrl != null ? NetworkImage(avatarUrl) : null,
            child: avatarUrl == null
                ? Text(initial,
                    style: const TextStyle(fontSize: 11, color: Colors.white))
                : null,
          ),
        ),
      ),
    );
  }

  Widget _videoArea() {
    if (!_ready) return const Center(child: CircularProgressIndicator());
    final size = _c.value.size;
    final landscape = size.width > size.height;
    if (landscape) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
                aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
            const SizedBox(height: 22),
            GestureDetector(
              onTap: _openFull,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.screen_rotation_alt, size: 20),
                    SizedBox(width: 8),
                    Text('Full screen',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: VideoPlayer(_c),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final username =
        ((widget.video['profiles'] as Map?)?['username'] ?? 'user') as String;
    final caption = (widget.video['caption'] as String?) ?? '';
    final loc = (widget.video['location'] as String?) ?? '';
    final longCaption = caption.length > 60 || caption.contains('\n');
    const white = TextStyle(color: Colors.white, shadows: _shadow);

    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!_ready) return;
              setState(() => _c.value.isPlaying ? _pause() : _claim());
            },
            child: SizedBox.expand(child: _videoArea()),
          ),
          if (_ready && !_c.value.isPlaying)
            const IgnorePointer(
              child: Center(
                  child: Icon(Icons.play_arrow, size: 80, color: Colors.white54)),
            ),
          if (_ready)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                _c,
                allowScrubbing: false,
                padding: EdgeInsets.zero,
                colors: const VideoProgressColors(
                  playedColor: Colors.white,
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.transparent,
                ),
              ),
            ),
          Positioned(
            right: 10,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _avatar(username),
                _action(_ic(Icons.favorite, color: _liked ? const Color(0xFFFE2C55) : Colors.white),
                    _fmt(_likes), _toggleLike),
                _action(_ic(Icons.mode_comment), _fmt(_comments), _openComments),
                _action(_ic(Icons.bookmark, color: _saved ? Colors.amber : Colors.white),
                    _fmt(_saves), _toggleSave),
                _action(
                  Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.rotationY(math.pi),
                    child: _ic(Icons.reply),
                  ),
                  _fmt(_shares),
                  _share,
                ),
                _discWidget(username),
              ],
            ),
          ),
          Positioned(
            left: 12,
            right: 84,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loc.isNotEmpty) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.place, size: 18, color: Colors.greenAccent),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(loc,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                GestureDetector(
                  onTap: _openProfile,
                  child: Text('@$username',
                      style: white.copyWith(
                          fontWeight: FontWeight.bold, fontSize: 17)),
                ),
                if (caption.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(caption,
                      maxLines: _expanded ? null : 2,
                      overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                      style: white.copyWith(fontSize: 15)),
                  const SizedBox(height: 4),
                  Wrap(
                    children: [
                      if (longCaption)
                        GestureDetector(
                          onTap: () => setState(() => _expanded = !_expanded),
                          child: Text(_expanded ? 'less' : '...more',
                              style: white.copyWith(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                        ),
                      if (longCaption)
                        Text(' | ', style: white.copyWith(color: Colors.white54)),
                      GestureDetector(
                        onTap: () => _translate(caption),
                        child: Text('See translation',
                            style: white.copyWith(
                                fontWeight: FontWeight.bold, fontSize: 14)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.music_note, size: 16, shadows: _shadow),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text('Original sound - $username',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: white.copyWith(fontSize: 14)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FullScreenPlayer extends StatefulWidget {
  final VideoPlayerController controller;
  const FullScreenPlayer({super.key, required this.controller});

  @override
  State<FullScreenPlayer> createState() => _FullScreenPlayerState();
}

class _FullScreenPlayerState extends State<FullScreenPlayer> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    widget.controller.play();
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => c.value.isPlaying ? c.pause() : c.play()),
            child: Center(
              child: AspectRatio(
                  aspectRatio: c.value.aspectRatio, child: VideoPlayer(c)),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            child: SafeArea(
              child: IconButton(
                icon: const Icon(Icons.arrow_back, shadows: _shadow),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
