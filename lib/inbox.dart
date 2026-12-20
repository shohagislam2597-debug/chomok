import 'package:flutter/material.dart';
import 'config.dart';
import 'chat.dart';
import 'people.dart';
import 'stories.dart';

Future<List<Map<String, dynamic>>> loadInboxItems() async {
  final me = supabase.auth.currentUser!.id;
  final items = <Map<String, dynamic>>[];

  final vids = await supabase.from('videos').select('id').eq('user_id', me);
  final ids = (vids as List).map((v) => v['id'] as String).toList();

  if (ids.isNotEmpty) {
    final likes = await supabase
        .from('likes')
        .select('created_at, profiles!user_id(username)')
        .inFilter('video_id', ids)
        .neq('user_id', me)
        .order('created_at', ascending: false)
        .limit(30);
    for (final l in (likes as List)) {
      items.add({
        'type': 'like',
        'at': (l['created_at'] ?? '') as String,
        'name': ((l['profiles'] as Map?)?['username'] ?? 'user') as String,
      });
    }
    final cs = await supabase
        .from('comments')
        .select('created_at, body, profiles!user_id(username)')
        .inFilter('video_id', ids)
        .neq('user_id', me)
        .order('created_at', ascending: false)
        .limit(30);
    for (final c in (cs as List)) {
      items.add({
        'type': 'comment',
        'at': (c['created_at'] ?? '') as String,
        'name': ((c['profiles'] as Map?)?['username'] ?? 'user') as String,
        'body': (c['body'] ?? '') as String,
      });
    }
  }

  final fs = await supabase
      .from('follows')
      .select('created_at, profiles!follower_id(username)')
      .eq('following_id', me)
      .order('created_at', ascending: false)
      .limit(30);
  for (final f in (fs as List)) {
    items.add({
      'type': 'follow',
      'at': (f['created_at'] ?? '') as String,
      'name': ((f['profiles'] as Map?)?['username'] ?? 'user') as String,
    });
  }

  items.sort((a, b) => (b['at'] as String).compareTo(a['at'] as String));
  return items;
}

Future<int> inboxUnread() async {
  try {
    final me = supabase.auth.currentUser!.id;
    final p = await supabase
        .from('profiles')
        .select('inbox_seen_at')
        .eq('id', me)
        .single();
    final seen = p['inbox_seen_at'] as String?;
    final items = await loadInboxItems();
    final valid = items.where((e) => (e['at'] as String).isNotEmpty).toList();
    if (seen == null) return valid.length;
    final s = DateTime.parse(seen);
    return valid
        .where((e) => DateTime.parse(e['at'] as String).isAfter(s))
        .length;
  } catch (_) {
    return 0;
  }
}

class InboxScreen extends StatefulWidget {
  final VoidCallback onSeen;
  const InboxScreen({super.key, required this.onSeen});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _convos = [];
  List<Map<String, dynamic>> _following = [];
  List<StoryGroup> _stories = [];
  Set<String> _followingIds = {};
  Map<String, dynamic>? _meProfile;
  int _newCount = 0;
  int _filter = 0; // 0 Main, 1 Online, 2 Following
  bool _loading = true;
  String? _error;
  late final String _me;

  @override
  void initState() {
    super.initState();
    _me = supabase.auth.currentUser!.id;
    _load();
  }

  Future<void> _load() async {
    try {
      _meProfile =
          await supabase.from('profiles').select().eq('id', _me).single();
    } catch (_) {}

    // অ্যাক্টিভিটি
    try {
      _items = await loadInboxItems();
      final seen = _meProfile?['inbox_seen_at'] as String?;
      final valid = _items.where((e) => (e['at'] as String).isNotEmpty);
      if (seen == null) {
        _newCount = valid.length;
      } else {
        final s = DateTime.parse(seen);
        _newCount = valid
            .where((e) => DateTime.parse(e['at'] as String).isAfter(s))
            .length;
      }
      await supabase.from('profiles').update({
        'inbox_seen_at': DateTime.now().toUtc().toIso8601String()
      }).eq('id', _me);
      widget.onSeen();
    } catch (_) {}

    // যাদের ফলো করি (উপরের সারির জন্য)
    try {
      final fr = await supabase
          .from('follows')
          .select('following_id')
          .eq('follower_id', _me);
      final ids = List<Map<String, dynamic>>.from(fr)
          .map((r) => r['following_id'].toString())
          .toList();
      _followingIds = ids.toSet();
      if (ids.isNotEmpty) {
        final p = await supabase
            .from('profiles')
            .select()
            .inFilter('id', ids);
        _following = List<Map<String, dynamic>>.from(p);
        _following.sort((a, b) {
          final oa = isOnline(a['last_seen_at'] as String?) ? 0 : 1;
          final ob = isOnline(b['last_seen_at'] as String?) ? 0 : 1;
          return oa.compareTo(ob);
        });
      } else {
        _following = [];
      }
    } catch (_) {}

    // স্টোরি
    try {
      _stories = await loadStoryGroups();
    } catch (_) {}

    // মেসেজ
    try {
      final data = await supabase
          .from('conversations')
          .select(
              'id, user1_id, user2_id, last_message, last_message_at, u1:profiles!user1_id(username, display_name, avatar_url, last_seen_at), u2:profiles!user2_id(username, display_name, avatar_url, last_seen_at)')
          .or('user1_id.eq.$_me,user2_id.eq.$_me')
          .order('last_message_at', ascending: false);
      _convos = List<Map<String, dynamic>>.from(data);
      _error = null;
    } catch (e) {
      _error = 'মেসেজ লোড করা যায়নি\n$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _openChat(String otherId, String name) async {
    try {
      final id = await getOrCreateConversation(otherId);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
              conversationId: id, otherUserId: otherId, otherUsername: name),
        ),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('চ্যাট খোলা যায়নি: $e')));
    }
  }

  Widget _avatar(String name, String? url, double r, {bool online = false}) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: r,
          backgroundColor: Colors.grey.shade800,
          backgroundImage: url != null ? NetworkImage(url) : null,
          child: url == null
              ? Text(name.isEmpty ? '?' : name[0].toUpperCase())
              : null,
        ),
        if (online)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: r * 0.55,
              height: r * 0.55,
              decoration: BoxDecoration(
                color: const Color(0xFF25D366),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black, width: 2.5),
              ),
            ),
          ),
      ],
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'People',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PeopleScreen())),
            icon: const Icon(Icons.person_add_alt, size: 27),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Inbox',
                    style:
                        TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                        color: Color(0xFF25D366), shape: BoxShape.circle),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Search',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PeopleScreen())),
            icon: const Icon(Icons.search, size: 28),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.more_horiz, size: 28),
          ),
        ],
      ),
    );
  }

  Future<void> _openStories(List<StoryGroup> list, int index) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => StoryViewer(groups: list, initialIndex: index)),
    );
    _load();
  }

  Future<void> _createStory() async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateStoryScreen()),
    );
    if (ok == true) _load();
  }

  Widget _ring({required bool unseen, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: unseen
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFF4D8D), Color(0xFF7C4DFF)])
            : null,
        color: unseen ? null : Colors.white24,
      ),
      child: Container(
        padding: const EdgeInsets.all(2.5),
        decoration:
            const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
        child: child,
      ),
    );
  }

  Widget _storiesRow() {
    final meName = (_meProfile?['username'] ?? 'me').toString();
    final meAvatar = _meProfile?['avatar_url'] as String?;
    StoryGroup? mineG;
    final others = <StoryGroup>[];
    for (final g in _stories) {
      if (g.userId == _me) {
        mineG = g;
      } else {
        others.add(g);
      }
    }
    final mine = mineG;
    final ordered = <StoryGroup>[if (mine != null) mine, ...others];
    final storyUserIds = others.map((g) => g.userId).toSet();

    return SizedBox(
      height: 128,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          // আমার স্টোরি / Create
          Container(
            width: 84,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                const SizedBox(height: 2),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: () =>
                          mine != null ? _openStories(ordered, 0) : _createStory(),
                      child: mine != null
                          ? _ring(
                              unseen: !mine.allSeen,
                              child: CircleAvatar(
                                radius: 35,
                                backgroundColor: Colors.grey.shade800,
                                backgroundImage: meAvatar != null
                                    ? NetworkImage(meAvatar)
                                    : null,
                                child: meAvatar == null
                                    ? Text(meName.isEmpty
                                        ? '?'
                                        : meName[0].toUpperCase())
                                    : null,
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: _avatar(meName, meAvatar, 39),
                            ),
                    ),
                    Positioned(
                      right: mine != null ? 0 : -2,
                      bottom: mine != null ? 0 : -2,
                      child: GestureDetector(
                        onTap: _createStory,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: const Color(0xFF20D5EC),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black, width: 2.5),
                          ),
                          child: const Icon(Icons.add,
                              size: 18, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: mine != null ? 6 : 8),
                Text(mine != null ? 'Your story' : 'Create',
                    maxLines: 1, style: const TextStyle(fontSize: 14)),
              ],
            ),
          ),
          // যাদের স্টোরি আছে
          for (final g in others) _storyGroupItem(g, ordered),
          // বাকি ফলো করা ইউজার (চ্যাটের জন্য)
          for (final u in _following)
            if (!storyUserIds.contains(u['id'].toString())) _storyItem(u),
        ],
      ),
    );
  }

  Widget _storyGroupItem(StoryGroup g, List<StoryGroup> ordered) {
    return GestureDetector(
      onTap: () => _openStories(ordered, ordered.indexOf(g)),
      onLongPress: () => _openChat(g.userId, g.name),
      child: Container(
        width: 84,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          children: [
            const SizedBox(height: 2),
            _ring(
              unseen: !g.allSeen,
              child: CircleAvatar(
                radius: 35,
                backgroundColor: Colors.grey.shade800,
                backgroundImage:
                    g.avatar != null ? NetworkImage(g.avatar!) : null,
                child: g.avatar == null
                    ? Text(g.name.isEmpty ? '?' : g.name[0].toUpperCase())
                    : null,
              ),
            ),
            const SizedBox(height: 6),
            Text(g.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: g.allSeen ? FontWeight.normal : FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _storyItem(Map<String, dynamic> u) {
    final name = (u['username'] ?? 'user').toString();
    final display = (u['display_name'] ?? '').toString();
    final online = isOnline(u['last_seen_at'] as String?);
    return GestureDetector(
      onTap: () => _openChat(u['id'].toString(), name),
      child: Container(
        width: 84,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          children: [
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.all(3.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: online
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF20D5EC), Color(0xFF25F4A5)])
                    : null,
                color: online ? null : Colors.white12,
              ),
              child: Container(
                padding: const EdgeInsets.all(2.5),
                decoration: const BoxDecoration(
                    color: Colors.black, shape: BoxShape.circle),
                child: CircleAvatar(
                  radius: 35,
                  backgroundColor: Colors.grey.shade800,
                  backgroundImage: u['avatar_url'] != null
                      ? NetworkImage(u['avatar_url'] as String)
                      : null,
                  child: u['avatar_url'] == null
                      ? Text(name[0].toUpperCase())
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(display.isNotEmpty ? display : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, int idx) {
    final sel = _filter == idx;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        onTap: () => setState(() => _filter = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            color: sel ? const Color(0xFF123B45) : Colors.white10,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: sel ? const Color(0xFF20D5EC) : Colors.white)),
        ),
      ),
    );
  }

  Widget _activityTile() {
    final names = <String>[];
    for (final it in _items) {
      final n = '@${it['name']}';
      if (!names.contains(n)) names.add(n);
      if (names.length == 2) break;
    }
    final total = _items.map((e) => e['name']).toSet().length;
    String sub;
    if (names.isEmpty) {
      sub = 'এখনো কোনো অ্যাক্টিভিটি নেই';
    } else if (total > names.length) {
      sub = '${names.join(', ')} and ${total - names.length} others';
    } else {
      sub = names.join(', ');
    }
    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ActivityScreen(items: _items)),
        );
        setState(() => _newCount = 0);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: const BoxDecoration(
                  color: Color(0xFFFE2C55), shape: BoxShape.circle),
              child: const Icon(Icons.bolt, color: Colors.white, size: 34),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Activity & new followers',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            if (_newCount > 0)
              Container(
                constraints: const BoxConstraints(minWidth: 24),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                    color: const Color(0xFFFE2C55),
                    borderRadius: BorderRadius.circular(12)),
                child: Text('$_newCount',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _convoTile(Map<String, dynamic> c) {
    final isUser1 = c['user1_id'] == _me;
    final other = (isUser1 ? c['u2'] : c['u1']) as Map?;
    final otherId = (isUser1 ? c['user2_id'] : c['user1_id']).toString();
    final name = (other?['username'] ?? 'user').toString();
    final display = (other?['display_name'] ?? '').toString();
    final avatarUrl = other?['avatar_url'] as String?;
    final lastSeen = other?['last_seen_at'] as String?;
    final lastMsg = (c['last_message'] as String?) ?? '';
    final online = isOnline(lastSeen);
    final shownName = display.isNotEmpty ? display : name;
    final sub = lastMsg.isNotEmpty
        ? lastMsg
        : (online ? 'Active now' : 'Say hi to $shownName');
    final time = lastMsg.isNotEmpty
        ? timeAgoShort(c['last_message_at'] as String?)
        : '';
    return InkWell(
      onTap: () => _openChat(otherId, name),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            _avatar(name, avatarUrl, 31, online: online),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shownName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, color: Colors.white54)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (time.isNotEmpty)
              Text(time,
                  style: const TextStyle(color: Colors.white54, fontSize: 13))
            else
              const Icon(Icons.photo_camera_outlined,
                  size: 30, color: Colors.white60),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _shownConvos {
    return _convos.where((c) {
      final isUser1 = c['user1_id'] == _me;
      final other = (isUser1 ? c['u2'] : c['u1']) as Map?;
      final otherId = (isUser1 ? c['user2_id'] : c['user1_id']).toString();
      if (_filter == 1) return isOnline(other?['last_seen_at'] as String?);
      if (_filter == 2) return _followingIds.contains(otherId);
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final convos = _shownConvos;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: _loading
                    ? ListView(children: const [
                        SizedBox(height: 200),
                        Center(child: CircularProgressIndicator()),
                      ])
                    : ListView(
                        padding: const EdgeInsets.only(bottom: 90),
                        children: [
                          _storiesRow(),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            child: Row(
                              children: [
                                _chip('Main ${_convos.length}', 0),
                                _chip('Online', 1),
                                _chip('Following', 2),
                              ],
                            ),
                          ),
                          _activityTile(),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(_error!, textAlign: TextAlign.center),
                            )
                          else if (convos.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: Text('কোনো মেসেজ নেই')),
                            )
                          else
                            for (final c in convos) _convoTile(c),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ActivityScreen extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const ActivityScreen({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Activity & new followers')),
      body: items.isEmpty
          ? const Center(child: Text('এখনো কোনো নোটিফিকেশন নেই'))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final it = items[i];
                final at = it['at'] as String;
                final date = at.length >= 10 ? at.substring(0, 10) : '';
                IconData icon;
                Color color;
                String text;
                switch (it['type']) {
                  case 'like':
                    icon = Icons.favorite;
                    color = const Color(0xFFFE2C55);
                    text = '@${it['name']} আপনার ভিডিও like করেছে';
                    break;
                  case 'comment':
                    icon = Icons.mode_comment;
                    color = Colors.lightBlueAccent;
                    text = '@${it['name']} comment করেছে: ${it['body']}';
                    break;
                  default:
                    icon = Icons.person_add;
                    color = Colors.greenAccent;
                    text = '@${it['name']} আপনাকে follow করেছে';
                }
                return ListTile(
                  leading: Icon(icon, color: color),
                  title: Text(text),
                  subtitle: Text(date),
                );
              },
            ),
    );
  }
}
