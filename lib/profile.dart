import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'config.dart';
import 'feed.dart';
import 'inbox.dart';
import 'edit_profile.dart';
import 'chat.dart';
import 'settings.dart';
import 'blocked.dart';
import 'video_thumb.dart';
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
    pauseAllVideos();
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) => resumeTopVideo());
    super.dispose();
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

  void _msg(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  String _fmt(int n) => n
      .toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');

  void _openFollowList(String mode, String title) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            FollowListScreen(userId: _id, mode: mode, title: title),
      ),
    ).then((_) => _load());
  }

  Future<void> _togglePin(Map<String, dynamic> v) async {
    final pinned = v['is_pinned'] == true;
    try {
      await supabase
          .from('videos')
          .update({'is_pinned': !pinned}).eq('id', v['id']);
      setState(() => v['is_pinned'] = !pinned);
    } catch (e) {
      _msg('পিন করা যায়নি: $e');
    }
  }

  Future<void> _deleteVideo(Map<String, dynamic> v) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ভিডিও মুছবেন?'),
        content: const Text('মুছলে আর ফিরে পাওয়া যাবে না।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.from('videos').delete().eq('id', v['id']);
      setState(() => _videos.removeWhere((x) => x['id'] == v['id']));
    } catch (e) {
      _msg('মোছা যায়নি: $e');
    }
  }

  void _videoMenu(Map<String, dynamic> v) {
    if (!_isMe) return;
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(v['is_pinned'] == true
                  ? Icons.push_pin_outlined
                  : Icons.push_pin),
              title: Text(v['is_pinned'] == true ? 'Unpin' : 'Pin to profile'),
              onTap: () {
                Navigator.pop(context);
                _togglePin(v);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('Delete',
                  style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                Navigator.pop(context);
                _deleteVideo(v);
              },
            ),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _publicVideos {
    final l = _videos.where((v) => (v['privacy'] ?? 'public') != 'private');
    final pinned = l.where((v) => v['is_pinned'] == true).toList();
    final rest = l.where((v) => v['is_pinned'] != true).toList();
    return [...pinned, ...rest];
  }

  List<Map<String, dynamic>> get _privateVideos =>
      _videos.where((v) => v['privacy'] == 'private').toList();

  List<Map<String, dynamic>> get _currentList {
    final tab = _isMe ? _tab.clamp(0, 3) : 0;
    if (tab == 0) return _publicVideos;
    if (tab == 1) return _privateVideos;
    if (tab == 2) return _savedVideos;
    return _likedVideos;
  }

  void _openVideo(Map<String, dynamic> v) {
    var list = _currentList;
    var idx = list.indexWhere((x) => x['id'] == v['id']);
    if (idx < 0) {
      list = [v];
      idx = 0;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoPager(videos: list, initialIndex: idx),
      ),
    );
  }

  Widget _circleBtn(IconData icon, VoidCallback? onTap, {String? tip}) =>
      Container(
        width: 40,
        height: 40,
        margin: const EdgeInsets.only(left: 8),
        decoration:
            const BoxDecoration(color: Colors.black38, shape: BoxShape.circle),
        child: IconButton(
          tooltip: tip,
          padding: EdgeInsets.zero,
          onPressed: onTap,
          icon: Icon(icon, size: 21, color: Colors.white),
        ),
      );

  Widget _statItem(String label, int n, VoidCallback? onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(right: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_fmt(n),
                  style: const TextStyle(
                      fontSize: 21, fontWeight: FontWeight.w800)),
              Text(label,
                  style: const TextStyle(color: Colors.white60, fontSize: 14)),
            ],
          ),
        ),
      );

  Widget _header(String username, String displayName, String? avatarUrl) {
    final coverUrl = _profile?['cover_url'] as String?;
    final bio = (_profile?['bio'] as String?) ?? '';
    final top = MediaQuery.of(context).padding.top;

    Widget cover;
    if (coverUrl != null && coverUrl.isNotEmpty) {
      // কভারের নিচে ঝাপসা প্রোফাইল ছবি রাখা হলো, যাতে কভারের ফাঁকা অংশ কালো না দেখায়
      cover = Stack(
        fit: StackFit.expand,
        children: [
          if (avatarUrl != null)
            ClipRect(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Image.network(avatarUrl,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity),
              ),
            ),
          Image.network(
            coverUrl,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            width: double.infinity,
            height: double.infinity,
          ),
        ],
      );
    } else if (avatarUrl != null) {
      cover = ClipRect(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Image.network(avatarUrl, fit: BoxFit.cover),
        ),
      );
    } else {
      cover = Container(color: Colors.grey.shade900);
    }

    final showPlus = _isMe || !_isFollowing;

    return Stack(
      children: [
        Positioned.fill(child: cover),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withOpacity(0.25),
                  Colors.transparent,
                  Colors.black.withOpacity(0.35),
                  Colors.black.withOpacity(0.85),
                  Colors.black,
                ],
                stops: const [0, 0.25, 0.6, 0.88, 1],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, top + 8, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (_isMe)
                    _circleBtn(Icons.edit_outlined,
                        _profile == null ? null : _openEdit,
                        tip: 'Edit profile')
                  else
                    _circleBtn(Icons.arrow_back, () => Navigator.maybePop(context)),
                  const Spacer(),
                  if (_isMe)
                    _circleBtn(
                      Icons.notifications_none,
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => InboxScreen(onSeen: () {})),
                      ),
                      tip: 'Inbox',
                    ),
                  _circleBtn(Icons.ios_share, _share, tip: 'Share'),
                  if (_isMe)
                    _circleBtn(
                      Icons.menu,
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SettingsScreen()),
                      ),
                      tip: 'Settings',
                    )
                  else
                    Container(
                      width: 40,
                      height: 40,
                      margin: const EdgeInsets.only(left: 8),
                      decoration: const BoxDecoration(
                          color: Colors.black38, shape: BoxShape.circle),
                      child: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.more_horiz,
                            size: 21, color: Colors.white),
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
                    ),
                ],
              ),
              const SizedBox(height: 56),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName.isNotEmpty ? displayName : username,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 27,
                              fontWeight: FontWeight.w900,
                              height: 1.1),
                        ),
                        const SizedBox(height: 4),
                        Text('@$username',
                            style: const TextStyle(
                                color: Colors.white60, fontSize: 15)),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _statItem('Following', _following,
                                () => _openFollowList('following', 'Following')),
                            _statItem('Followers', _followers,
                                () => _openFollowList('followers', 'Followers')),
                            _statItem('Likes', _totalLikes, null),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: const BoxDecoration(
                            color: Colors.white, shape: BoxShape.circle),
                        child: CircleAvatar(
                          radius: 42,
                          backgroundColor: Colors.grey.shade800,
                          backgroundImage:
                              avatarUrl != null ? NetworkImage(avatarUrl) : null,
                          child: avatarUrl == null
                              ? Text(
                                  username.isEmpty
                                      ? '?'
                                      : username[0].toUpperCase(),
                                  style: const TextStyle(fontSize: 30))
                              : null,
                        ),
                      ),
                      if (showPlus)
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: GestureDetector(
                            onTap: _isMe ? _openEdit : _toggleFollow,
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: const Color(0xFF20D5EC),
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.black, width: 2),
                              ),
                              child: const Icon(Icons.add,
                                  size: 19, color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: _isMe ? _openEdit : null,
                child: Text(
                  bio.isNotEmpty ? bio : (_isMe ? 'Tap to add bio' : ''),
                  style: TextStyle(
                      fontSize: 14.5,
                      height: 1.35,
                      color: bio.isNotEmpty ? Colors.white : Colors.white54),
                ),
              ),
              const SizedBox(height: 14),
              if (_isMe)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _openEdit,
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.white24,
                            foregroundColor: Colors.white),
                        child: const Text('Edit profile'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: _share,
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.white24,
                            foregroundColor: Colors.white),
                        child: const Text('Share profile'),
                      ),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _toggleFollow,
                        style: _isFollowing
                            ? FilledButton.styleFrom(
                                backgroundColor: Colors.white24,
                                foregroundColor: Colors.white)
                            : FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFFE2C55),
                                foregroundColor: Colors.white),
                        child: Text(_isFollowing ? 'Following' : 'Follow'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: _openMessage,
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.white24,
                            foregroundColor: Colors.white),
                        child: const Text('Message'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tile(Map<String, dynamic> v) {
    final views = (v['views'] as num?)?.toInt() ?? 0;
    final pinned = v['is_pinned'] == true;
    return GestureDetector(
      onTap: () => _openVideo(v),
      onLongPress: () => _videoMenu(v),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (v['video_url'] != null)
            VideoThumb(url: v['video_url'] as String)
          else
            Container(color: Colors.grey.shade900),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 54,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black54],
                ),
              ),
            ),
          ),
          if (pinned)
            Positioned(
              left: 6,
              top: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFE2C55),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const Text('Pinned',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white)),
              ),
            ),
          Positioned(
            left: 6,
            bottom: 5,
            child: Row(
              children: [
                const Icon(Icons.play_arrow_outlined,
                    size: 20, color: Colors.white),
                const SizedBox(width: 2),
                Text(_fmt(views),
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        shadows: [Shadow(blurRadius: 4, color: Colors.black54)])),
              ],
            ),
          ),
        ],
      ),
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

    final tabIcons = _isMe
        ? const [
            Icons.grid_on_rounded,
            Icons.lock_outline,
            Icons.bookmark_border,
            Icons.favorite_border,
          ]
        : const [Icons.grid_on_rounded];
    final tab = _tab.clamp(0, tabIcons.length - 1);

    List<Map<String, dynamic>> list;
    String emptyText;
    if (tab == 0) {
      list = _publicVideos;
      emptyText = 'কোনো ভিডিও নেই';
    } else if (tab == 1) {
      list = _privateVideos;
      emptyText = 'কোনো প্রাইভেট ভিডিও নেই';
    } else if (tab == 2) {
      list = _savedVideos;
      emptyText = 'কোনো সেভ করা ভিডিও নেই';
    } else {
      list = _likedVideos;
      emptyText = 'কোনো like করা ভিডিও নেই';
    }

    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _profile == null
              ? const Center(child: Text('প্রোফাইল পাওয়া যায়নি'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                          child: _header(username, displayName, avatarUrl)),
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _TabsDelegate(
                          icons: tabIcons,
                          index: tab,
                          onTap: (i) => setState(() => _tab = i),
                          bg: Theme.of(context).scaffoldBackgroundColor,
                        ),
                      ),
                      if (list.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 60),
                            child: Align(
                                alignment: Alignment.topCenter,
                                child: Text(emptyText,
                                    style:
                                        const TextStyle(color: Colors.grey))),
                          ),
                        )
                      else
                        SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 1.5,
                            crossAxisSpacing: 1.5,
                            childAspectRatio: 0.75,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (_, i) => _tile(list[i]),
                            childCount: list.length,
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _TabsDelegate extends SliverPersistentHeaderDelegate {
  final List<IconData> icons;
  final int index;
  final ValueChanged<int> onTap;
  final Color bg;
  _TabsDelegate(
      {required this.icons,
      required this.index,
      required this.onTap,
      required this.bg});

  @override
  double get minExtent => 48;
  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: bg,
      child: Row(
        children: [
          for (var i = 0; i < icons.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => onTap(i),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(),
                    Icon(icons[i],
                        size: 24,
                        color: i == index ? Colors.white : Colors.white38),
                    const Spacer(),
                    Container(
                      height: 2,
                      width: 56,
                      color: i == index ? Colors.white : Colors.transparent,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TabsDelegate old) => true;
}
