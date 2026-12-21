import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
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
  bool _isGrid = true;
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
      final fr = await supabase
          .from('follows')
          .select('follower_id')
          .eq('following_id', _id);
      final fg = await supabase
          .from('follows')
          .select('following_id')
          .eq('follower_id', _id);
      final frl = List<Map<String, dynamic>>.from(fr);
      final vl = List<Map<String, dynamic>>.from(v);
      _videos = vl;
      _followers = frl.length;
      _following = (fg as List).length;
      _isFollowing = frl.any((f) => f['follower_id'] == _me);
      _totalLikes =
          vl.fold(0, (s, vid) => s + ((vid['likes'] as List?)?.length ?? 0));
      if (_isMe) {
        final b = await supabase
            .from('bookmarks')
            .select('video_id')
            .eq('user_id', _me);
        final savedIds = (b as List).map((e) => e['video_id'] as String).toList();
        if (savedIds.isNotEmpty) {
          final sv = await supabase
              .from('videos')
              .select(feedSelect)
              .inFilter('id', savedIds);
          _savedVideos = List<Map<String, dynamic>>.from(sv);
        } else {
          _savedVideos = [];
        }
        final lk =
            await supabase.from('likes').select('video_id').eq('user_id', _me);
        final likedIds = (lk as List).map((e) => e['video_id'] as String).toList();
        if (likedIds.isNotEmpty) {
          final lv = await supabase
              .from('videos')
              .select(feedSelect)
              .inFilter('id', likedIds);
          _likedVideos = List<Map<String, dynamic>>.from(lv);
        } else {
          _likedVideos = [];
        }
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
        await supabase
            .from('follows')
            .insert({'follower_id': _me, 'following_id': _id});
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
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Block')),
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

  Widget _stat(String label, int n, {VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              Text('$n',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              Text(label, style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );

  void _openVideo(Map<String, dynamic> v) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          extendBodyBehindAppBar: true,
          appBar:
              AppBar(backgroundColor: Colors.transparent, elevation: 0),
          body: VideoCard(video: v, active: true),
        ),
      ),
    );
  }

  Widget _gridView(List<Map<String, dynamic>> list, String emptyText) {
    if (list.isEmpty) return Center(child: Text(emptyText));
    return GridView.builder(
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
        childAspectRatio: 0.7,
      ),
      itemCount: list.length,
      itemBuilder: (_, i) {
        final v = list[i];
        final views = (v['views'] as num?)?.toInt() ?? 0;
        return GestureDetector(
          onTap: () => _openVideo(v),
          child: _VideoThumb(
            url: v['video_url'] as String,
            caption: (v['caption'] as String?) ?? '',
            views: views,
          ),
        );
      },
    );
  }

  Widget _listView(List<Map<String, dynamic>> list, String emptyText) {
    if (list.isEmpty) return Center(child: Text(emptyText));
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final v = list[i];
        final views = (v['views'] as num?)?.toInt() ?? 0;
        final likes = (v['likes'] as List?)?.length ?? 0;
        return ListTile(
          leading: Container(
            width: 48,
            height: 64,
            color: Colors.grey.shade900,
            child: const Icon(Icons.play_circle_outline),
          ),
          title: Text((v['caption'] as String?)?.isEmpty ?? true
              ? '(ক্যাপশন নেই)'
              : v['caption'] as String,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('$views views · $likes likes'),
          onTap: () => _openVideo(v),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final username = (_profile?['username'] ?? '') as String;
    final displayName = (_profile?['display_name'] as String?) ?? '';
    final avatarUrl = _profile?['avatar_url'] as String?;

    if (!_loading && !_isMe && (_iBlocked || _blockedMe)) {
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
                  OutlinedButton(
                      onPressed: _toggleBlock, child: const Text('Unblock')),
                ],
              ],
            ),
          ),
        ),
      );
    }

    List<Map<String, dynamic>> list;
    String emptyText;
    if (_tab == 0) {
      list = _videos;
      emptyText = 'কোনো ভিডিও নেই';
    } else if (_tab == 1) {
      list = _savedVideos;
      emptyText = 'কোনো সেভ করা ভিডিও নেই';
    } else {
      list = _likedVideos;
      emptyText = 'কোনো like করা ভিডিও নেই';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(username.isEmpty ? 'Profile' : '@$username'),
        actions: [
          if (_isMe)
            IconButton(
              tooltip: 'Inbox',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => InboxScreen(onSeen: () {})),
              ),
              icon: const Icon(Icons.notifications_none),
            ),
          IconButton(
              tooltip: 'Share', onPressed: _share, icon: const Icon(Icons.ios_share)),
          if (_isMe) ...[
            IconButton(
              tooltip: 'Edit profile',
              onPressed: _profile == null ? null : _openEdit,
              icon: const Icon(Icons.edit),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              ),
              icon: const Icon(Icons.menu),
            ),
          ] else
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'block') _toggleBlock();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'block',
                  child: Text(_iBlocked ? 'Unblock' : 'Block'),
                ),
              ],
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _profile == null
              ? const Center(child: Text('প্রোফাইল পাওয়া যায়নি'))
              : Column(
                  children: [
                    const SizedBox(height: 16),
                    CircleAvatar(
                      radius: 40,
                      backgroundImage:
                          avatarUrl != null ? NetworkImage(avatarUrl) : null,
                      child: avatarUrl == null
                          ? Text(
                              username.isEmpty ? '?' : username[0].toUpperCase(),
                              style: const TextStyle(fontSize: 32))
                          : null,
                    ),
                    const SizedBox(height: 8),
                    if (displayName.isNotEmpty)
                      Text(displayName,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _stat('Following', _following, onTap: () => _openList(false)),
                        _stat('Followers', _followers, onTap: () => _openList(true)),
                        _stat('Likes', _totalLikes),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: GestureDetector(
                        onTap: _isMe ? _openEdit : null,
                        child: Text(
                          (_profile?['bio'] as String?)?.isNotEmpty == true
                              ? _profile!['bio'] as String
                              : (_isMe ? 'Tap to add bio' : ''),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: ((_profile?['bio'] as String?)
                                          ?.isNotEmpty ??
                                      false)
                                  ? Colors.white70
                                  : Colors.grey),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_isMe)
                      OutlinedButton(
                          onPressed: _openEdit, child: const Text('Edit profile'))
                    else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FilledButton(
                            onPressed: _toggleFollow,
                            style: _isFollowing
                                ? FilledButton.styleFrom(
                                    backgroundColor: Colors.grey.shade800)
                                : null,
                            child:
                                Text(_isFollowing ? 'Following' : 'Follow'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _openMessage,
                            icon: const Icon(Icons.chat_bubble_outline, size: 18),
                            label: const Text('Message'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                              onPressed: _share, child: const Text('Share')),
                        ],
                      ),
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => setState(() => _tab = 0),
                            child: Text('Videos',
                                style: TextStyle(
                                    fontWeight: _tab == 0
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: _tab == 0
                                        ? Colors.white
                                        : Colors.grey)),
                          ),
                        ),
                        if (_isMe)
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => _tab = 1),
                              child: Text('Saved',
                                  style: TextStyle(
                                      fontWeight: _tab == 1
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: _tab == 1
                                          ? Colors.white
                                          : Colors.grey)),
                            ),
                          ),
                        if (_isMe)
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => _tab = 2),
                              child: Text('Liked',
                                  style: TextStyle(
                                      fontWeight: _tab == 2
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: _tab == 2
                                          ? Colors.white
                                          : Colors.grey)),
                            ),
                          ),
                        IconButton(
                          tooltip: 'View',
                          onPressed: () => setState(() => _isGrid = !_isGrid),
                          icon: Icon(_isGrid
                              ? Icons.view_agenda_outlined
                              : Icons.grid_on),
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: _isGrid
                          ? _gridView(list, emptyText)
                          : _listView(list, emptyText),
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
  const _VideoThumb(
      {required this.url, required this.caption, required this.views});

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
                  style: const TextStyle(
                      fontSize: 11, color: Colors.white, shadows: shadow)),
            ],
          ),
        ),
      ],
    );
  }
}
