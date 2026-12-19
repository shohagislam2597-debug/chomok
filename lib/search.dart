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
  bool _loading = false;
  bool _searched = false;

  Future<void> _search() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty) return;
    setState(() => _loading = true);
    try {
      final u = await supabase
          .from('profiles')
          .select('id, username')
          .ilike('username', '%$q%')
          .limit(20);
      final v = await supabase
          .from('videos')
          .select(feedSelect)
          .ilike('caption', '%$q%')
          .order('created_at', ascending: false)
          .limit(20);
      _users = List<Map<String, dynamic>>.from(u);
      _vids = List<Map<String, dynamic>>.from(v);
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
              hintText: 'Search', border: InputBorder.none),
        ),
        actions: [
          IconButton(onPressed: _search, icon: const Icon(Icons.search)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_searched && _users.isEmpty && _vids.isEmpty)
              ? const Center(child: Text('কিছু পাওয়া যায়নি'))
              : ListView(
                  children: [
                    if (_users.isNotEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text('Users',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    for (final u in _users)
                      ListTile(
                        leading: CircleAvatar(
                          child: Text((u['username'] as String).isEmpty
                              ? '?'
                              : (u['username'] as String)[0].toUpperCase()),
                        ),
                        title: Text('@${u['username']}'),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  ProfileScreen(userId: u['id'] as String)),
                        ),
                      ),
                    if (_vids.isNotEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text('Videos',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    for (final v in _vids)
                      ListTile(
                        leading: const Icon(Icons.play_circle_outline),
                        title: Text((v['caption'] as String?) ?? '',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                            '@${(v['profiles'] as Map?)?['username'] ?? 'user'}'),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              extendBodyBehindAppBar: true,
                              appBar: AppBar(
                                  backgroundColor: Colors.transparent,
                                  elevation: 0),
                              body: VideoCard(video: v, active: true),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
