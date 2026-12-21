import 'package:flutter/material.dart';
import 'config.dart';
import 'feed.dart';
import 'profile.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _vids = [];
  List<Map<String, dynamic>> _tags = [];
  bool _loading = false;
  bool _searched = false;

  @override
  void initState() {
    super.initState();
    _loadTrending();
  }

  Future<void> _loadTrending() async {
    try {
      final rows = await supabase
          .from('videos')
          .select('hashtags')
          .order('created_at', ascending: false)
          .limit(300);
      final counts = <String, int>{};
      for (final r in (rows as List)) {
        for (final t in ((r['hashtags'] as List?) ?? [])) {
          counts[t as String] = (counts[t] ?? 0) + 1;
        }
      }
      final list = counts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      _tags = list
          .take(20)
          .map((e) => {'tag': e.key, 'count': e.value})
          .toList();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _search() async {
    final raw = _ctrl.text.trim();
    if (raw.isEmpty) return;
    setState(() => _loading = true);
    try {
      if (raw.startsWith('#')) {
        final tag = raw.substring(1).toLowerCase();
        final v = await supabase
            .from('videos')
            .select(feedSelect)
            .contains('hashtags', [tag])
            .order('created_at', ascending: false)
            .limit(30);
        _vids = List<Map<String, dynamic>>.from(v);
        _users = [];
      } else {
        final u = await supabase
            .from('profiles')
            .select('id, username, avatar_url')
            .ilike('username', '%$raw%')
            .limit(20);
        final v = await supabase
            .from('videos')
            .select(feedSelect)
            .ilike('caption', '%$raw%')
            .order('created_at', ascending: false)
            .limit(20);
        _users = List<Map<String, dynamic>>.from(u);
        _vids = List<Map<String, dynamic>>.from(v);
      }
    } catch (_) {
      _users = [];
      _vids = [];
    }
    if (mounted) {
      setState(() {
        _loading = false;
        _searched = true;
      });
    }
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

  Widget _results() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (!_searched) {
      if (_tags.isEmpty) {
        return const Center(child: Text('খুঁজতে কিছু লিখুন'));
      }
      return ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text('ট্রেন্ডিং হ্যাশট্যাগ',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          for (final t in _tags)
            ListTile(
              leading: const Icon(Icons.tag),
              title: Text('#${t['tag']}'),
              subtitle: Text('${t['count']} টি ভিডিও'),
              onTap: () {
                _ctrl.text = '#${t['tag']}';
                _search();
              },
            ),
        ],
      );
    }
    if (_users.isEmpty && _vids.isEmpty) {
      return const Center(child: Text('কিছু পাওয়া যায়নি'));
    }
    return ListView(
      children: [
        if (_users.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Users', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        for (final u in _users)
          ListTile(
            leading: CircleAvatar(
              backgroundImage: u['avatar_url'] != null
                  ? NetworkImage(u['avatar_url'] as String)
                  : null,
              child: u['avatar_url'] == null
                  ? Text((u['username'] as String).isEmpty
                      ? '?'
                      : (u['username'] as String)[0].toUpperCase())
                  : null,
            ),
            title: Text('@${u['username']}'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => ProfileScreen(userId: u['id'] as String)),
            ),
          ),
        if (_vids.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Videos', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        for (final v in _vids)
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: Text((v['caption'] as String?) ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('@${(v['profiles'] as Map?)?['username'] ?? 'user'}'),
            onTap: () => _openVideo(v),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: const InputDecoration(
              hintText: 'Search / #hashtag', border: InputBorder.none),
        ),
        actions: [
          IconButton(onPressed: _search, icon: const Icon(Icons.search)),
        ],
      ),
      body: _results(),
    );
  }
}

class HashtagScreen extends StatefulWidget {
  final String tag;
  const HashtagScreen({super.key, required this.tag});

  @override
  State<HashtagScreen> createState() => _HashtagScreenState();
}

class _HashtagScreenState extends State<HashtagScreen> {
  List<Map<String, dynamic>> _vids = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await supabase
          .from('videos')
          .select(feedSelect)
          .contains('hashtags', [widget.tag])
          .order('created_at', ascending: false)
          .limit(50);
      _vids = List<Map<String, dynamic>>.from(v);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('#${widget.tag}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _vids.isEmpty
              ? const Center(child: Text('এই ট্যাগে এখনো কোনো ভিডিও নেই'))
              : GridView.builder(
                  padding: const EdgeInsets.all(2),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                    childAspectRatio: 0.7,
                  ),
                  itemCount: _vids.length,
                  itemBuilder: (_, i) {
                    final v = _vids[i];
                    return GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            extendBodyBehindAppBar: true,
                            appBar: AppBar(
                                backgroundColor: Colors.transparent, elevation: 0),
                            body: VideoCard(video: v, active: true),
                          ),
                        ),
                      ),
                      child: Container(
                        color: Colors.grey.shade900,
                        padding: const EdgeInsets.all(6),
                        child: Center(
                          child: Text((v['caption'] as String?) ?? '',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 11)),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
