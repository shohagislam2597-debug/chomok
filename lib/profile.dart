import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'config.dart';
import 'feed.dart';
import 'inbox.dart';
import 'edit_profile.dart';
import 'chat.dart';
import 'settings.dart';
import 'blocked.dart';
import 'follow_list.dart';

class ProfileScreen extends StatefulWidget {
  final String? userId;
  const ProfileScreen({super.key, this.userId});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final String _me;
  String get _id => widget.userId ?? _me;
  bool get _isMe => _id == _me;

  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _videos = [];
  List<Map<String, dynamic>> _savedVideos = [];
  List<Map<String, dynamic>> _likedVideos = [];
  int _followers = 0;
  int _following = 0;
  int _totalLikes = 0;
  int _tab = 0;
  bool _isFollowing = false;
  bool _iBlocked = false;
  bool _blockedMe = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _me = supabase.auth.currentUser!.id;
    _load();
  }

  Future<void> _load() async {
    try {
      if (!_isMe) {
        _iBlocked = await iBlocked(_id);
        _blockedMe = await blockedByOther(_id);
      }
      final p = await supabase.from('profiles').select().eq('id', _id).single();
      _profile = p;
      if (!_isMe && (_iBlocked || _blockedMe)) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final v = await supabase
          .from('videos')
          .select(feedSelect)
          .eq('user_id', _id)
          .order('created_at', ascending: false);
      final fr = await supabase.from('follows').select('follower_id').eq('following_id', _id);
      final fg = await supabase.from('follows').select('following_id').eq('follower_id', _id);
      final frl = List<Map<String, dynamic>>.from(fr);
      final vl = List<Map<String, dynamic>>.from(v);
      _videos = vl;
      _followers = frl.length;
      _following = (fg as List).length;
      _isFollowing = frl.any((f) => f['follower_id'] == _me);
      _totalLikes = vl.fold(0, (s, vid) => s + ((vid['likes'] as List?)?.length ?? 0));
      if (_isMe) {
        final b = await supabase.from('bookmarks').select('video_id').eq('user_id', _me);
        final savedIds = (b as List).map((e) => e['video_id'] as String).toList();
        _savedVideos = savedIds.isEmpty
            ? []
            : List<Map<String, dynamic>>.from(await supabase
                .from('videos')
                .select(feedSelect)
                .inFilter('id', savedIds));
        final lk = await supabase.from('likes').select('video_id').eq('user_id', _me);
        final likedIds = (lk as List).map((e) => e['video_id'] as String).toList();
        _likedVideos = likedIds.isEmpty
            ? []
            : List<Map<String, dynamic>>.from(await supabase
                .from('videos')
                .select(feedSelect)
                .inFilter('id', likedIds));
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggleFollow() async {
    setState(() {
      _isFollowing = !_isFollowing;
      _followers += _isFollowing ? 1 : -1;
    });
    try {
      if (_isFollowing) {
        await supabase.from('follows').insert({'follower_id': _me, 'following_id': _id});
      } else {
        await supabase
            .from('follows')
            .delete()
            .eq('follower_id', _me)
            .eq('following_id', _id);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isFollowing = !_isFollowing;
          _followers += _isFollowing ? 1 : -1;
        });
      }
    }
  }

  void _share() {
    final name = (_profile?['username'] ?? '') as String;
    Share.share('Chomok-এ @$name-কে দেখুন!');
  }

  Future<void> _openEdit() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(profile: _profile!)),
    );
    if (changed == true) {
      setState(() => _loading = true);
      _load();
    }
  }

  Future<void> _openMessage() async {
    if (_iBlocked || _blockedMe) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ব্লক থাকায় মেসেজ পাঠানো যাবে না')));
      return;
    }
    final username = (_profile?['username'] ?? '') as String;
    final convoId = await getOrCreateConversation(_id);
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
            conversationId: convoId, otherUserId: _id, otherUsername: username),
      ),
    );
  }

  Future<void> _toggleBlock() async {
    final username = (_profile?['username'] ?? '') as String;
    if (_iBlocked) {
      try {
        await unblockUser(_id);
        setState(() {
          _iBlocked = false;
          _loading = true;
        });
        _load();
      } catch (_) {}
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Block'),
        content: Text('@$username-কে ব্লক করবেন? আপনারা একে অপরের ভিডিও বা মেসেজ দেখতে পাবেন না।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Block')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await blockUser(_id);
      setState(() {
        _iBlocked = true;
        _isFollowing = false;
      });
    } catch (_) {}
  }

  void _openList(bool followers) {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => FollowListScreen(userId: _id, followers: followers)),
    );
  }

  void _openVideo(Map<String, dynamic> v) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
          body: VideoCard(video: v, active: true),
        ),
      ),
    );
  }

  Widget _circleBtn(IconData icon, VoidCallback? onTap, {String? tip}) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Material(
        color: Colors.black38,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, color: Colors.white),
        ),
      ),
    );
  }

  Widget _stat(String label, int n, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$n', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _header(String username, String displayName, String? avatarUrl,
      String? coverUrl, String bio) {
    return Column(
      children: [
        SizedBox(
          height: 210,
          child: Stack(
            fit: StackFit.expand,
            children: [
              coverUrl != null
                  ? Image.network(coverUrl, fit: BoxFit.cover)
                  : Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFFF4D8D), Color(0xFF7C4DFF)]),
                      ),
                    ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                  ),
                ),
              ),
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: Row(
                    children: [
                      if (_isMe) _circleBtn(Icons.edit, _openEdit, tip: 'Edit profile'),
                      const Spacer(),
                      if (_isMe)
                        _circleBtn(Icons.notifications_none, () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => InboxScreen(onSeen: () {})),
                            ),
                            tip: 'Inbox'),
                      _circleBtn(Icons.ios_share, _share, tip: 'Share'),
                      if (_isMe)
                        _circleBtn(Icons.menu, () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const SettingsScreen()),
                            ),
                            tip: 'Settings')
                      else
                        _circleBtn(Icons.more_horiz, _toggleBlock,
                            tip: _iBlocked ? 'Unblock' : 'Block'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Transform.translate(
                  offset: const Offset(0, -40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(displayName.isNotEmpty ? displayName : username,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.bold)),
                      Text('@$username', style: const TextStyle(color: Colors.grey)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _stat('Following', _following, onTap: () => _openList(false)),
                          _stat('Followers', _followers, onTap: () => _openList(true)),
                          _stat('Likes', _totalLikes),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -48),
                child: Stack(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                          color: Colors.black, shape: BoxShape.circle),
                      child: CircleAvatar(
                        radius: 42,
                        backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                        child: avatarUrl == null
                            ? Text(username.isEmpty ? '?' : username[0].toUpperCase(),
                                style: const TextStyle(fontSize: 30))
                            : null,
                      ),
                    ),
                    if (_isMe)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: GestureDetector(
                          onTap: _openEdit,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                                color: Color(0xFF22D3EE), shape: BoxShape.circle),
                            child: const Icon(Icons.add, size: 18, color: Colors.black),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (bio.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Align(alignment: Alignment.centerLeft, child: Text(bio)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: _isMe
              ? Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                          onPressed: _openEdit, child: const Text('Edit profile')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                          onPressed: _share, child: const Text('Share profile')),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _toggleFollow,
                        style: _isFollowing
                            ? FilledButton.styleFrom(backgroundColor: Colors.grey.shade800)
                            : null,
                        child: Text(_isFollowing ? 'Following' : 'Follow'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openMessage,
                        icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        label: const Text('Message'),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _tabBar() {
    final icons = _isMe
        ? [Icons.grid_on, Icons.bookmark_border, Icons.favorite_border]
        : [Icons.grid_on];
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Colors.white12), bottom: BorderSide(color: Colors.white12)),
      ),
      child: Row(
        children: [
          for (int i = 0; i < icons.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _tab = i),
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color: _tab == i ? Colors.white : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Icon(icons[i],
                      color: _tab == i ? Colors.white : Colors.grey),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _blockedView(String username) {
    return Scaffold(
      appBar: AppBar(title: Text(username.isEmpty ? 'Profile' : '@$username')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block, size: 48, color: Colors.grey),
              const SizedBox(height: 16),
              Text(
                _blockedMe
                    ? 'এই অ্যাকাউন্ট থেকে আপনাকে ব্লক করা হয়েছে'
                    : 'আপনি @$username-কে ব্লক করেছেন',
                textAlign: TextAlign.center,
              ),
              if (_iBlocked) ...[
                const SizedBox(height: 16),
                OutlinedButton(onPressed: _toggleBlock, child: const Text('Unblock')),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final username = (_profile?['username'] ?? '') as String;
    final displayName = (_profile?['display_name'] as String?) ?? '';
    final avatarUrl = _profile?['avatar_url'] as String?;
    final coverUrl = _profile?['cover_url'] as String?;
    final bio = (_profile?['bio'] as String?) ?? '';

    if (!_loading && !_isMe && (_iBlocked || _blockedMe)) {
      return _blockedView(username);
    }

    final list = _tab == 0 ? _videos : (_tab == 1 ? _savedVideos : _likedVideos);
    final emptyText = _tab == 0
        ? 'কোনো ভিডিও নেই'
        : (_tab == 1 ? 'কোনো সেভ করা ভিডিও নেই' : 'কোনো like করা ভিডিও নেই');

    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _profile == null
              ? const Center(child: Text('প্রোফাইল পাওয়া যায়নি'))
              : CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: _header(username, displayName, avatarUrl, coverUrl, bio),
                    ),
                    SliverToBoxAdapter(child: _tabBar()),
                    if (list.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Center(child: Text(emptyText)),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.all(2),
                        sliver: SliverGrid(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                            childAspectRatio: 0.7,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (_, i) {
                              final v = list[i];
                              return GestureDetector(
                                onTap: () => _openVideo(v),
                                child: _VideoThumb(
                                  url: v['video_url'] as String,
                                  caption: (v['caption'] as String?) ?? '',
                                  views: (v['views'] as num?)?.toInt() ?? 0,
                                ),
                              );
                            },
                            childCount: list.length,
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _VideoThumb extends StatefulWidget {
  final String url;
  final String caption;
  final int views;
  const _VideoThumb({required this.url, required this.caption, required this.views});

  @override
  State<_VideoThumb> createState() => _VideoThumbState();
}

class _VideoThumbState extends State<_VideoThumb> {
  VideoPlayerController? _c;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      await c.initialize();
      await c.setVolume(0);
      await c.seekTo(Duration.zero);
      if (!mounted) {
        c.dispose();
        return;
      }
      setState(() {
        _c = c;
        _ready = true;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const shadow = [Shadow(blurRadius: 4, color: Colors.black)];
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: Colors.grey.shade900),
        if (_ready && _c != null)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: _c!.value.size.width,
              height: _c!.value.size.height,
              child: VideoPlayer(_c!),
            ),
          ),
        if (!_ready)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Text(widget.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11)),
            ),
          ),
        Positioned(
          left: 4,
          bottom: 4,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.play_arrow, size: 16, color: Colors.white, shadows: shadow),
              const SizedBox(width: 2),
              Text('${widget.views}',
                  style: const TextStyle(fontSize: 11, color: Colors.white, shadows: shadow)),
            ],
          ),
        ),
      ],
    );
  }
}
