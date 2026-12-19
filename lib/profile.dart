import 'package:flutter/material.dart';
import 'config.dart';
import 'feed.dart';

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
  int _followers = 0;
  int _following = 0;
  int _tab = 0;
  bool _isFollowing = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _me = supabase.auth.currentUser!.id;
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await supabase.from('profiles').select().eq('id', _id).single();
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
      _profile = p;
      _videos = List<Map<String, dynamic>>.from(v);
      _followers = frl.length;
      _following = (fg as List).length;
      _isFollowing = frl.any((f) => f['follower_id'] == _me);
      if (_isMe) {
        final b =
            await supabase.from('bookmarks').select('video_id').eq('user_id', _me);
        final ids = (b as List).map((e) => e['video_id'] as String).toList();
        if (ids.isNotEmpty) {
          final sv = await supabase
              .from('videos')
              .select(feedSelect)
              .inFilter('id', ids);
          _savedVideos = List<Map<String, dynamic>>.from(sv);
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

  Widget _stat(String label, int n) => Column(
        children: [
          Text('$n',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(color: Colors.grey)),
        ],
      );

  Widget _grid(List<Map<String, dynamic>> list, String emptyText) {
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
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.play_circle_outline, size: 32),
                const SizedBox(height: 6),
                Text(
                  ((v['caption'] as String?) ?? ''),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = (_profile?['username'] ?? '') as String;
    return Scaffold(
      appBar: AppBar(
        title: Text(name.isEmpty ? 'Profile' : '@$name'),
        actions: [
          if (_isMe)
            IconButton(
              tooltip: 'Logout',
              onPressed: () => supabase.auth.signOut(),
              icon: const Icon(Icons.logout),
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
                      child: Text(
                        name.isEmpty ? '?' : name[0].toUpperCase(),
                        style: const TextStyle(fontSize: 32),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _stat('Videos', _videos.length),
                        _stat('Followers', _followers),
                        _stat('Following', _following),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!_isMe)
                      FilledButton(
                        onPressed: _toggleFollow,
                        child: Text(_isFollowing ? 'Following' : 'Follow'),
                      ),
                    if (_isMe)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ChoiceChip(
                            label: const Text('Videos'),
                            selected: _tab == 0,
                            onSelected: (_) => setState(() => _tab = 0),
                          ),
                          const SizedBox(width: 10),
                          ChoiceChip(
                            label: const Text('Saved'),
                            selected: _tab == 1,
                            onSelected: (_) => setState(() => _tab = 1),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    Expanded(
                      child: _tab == 0
                          ? _grid(_videos, 'কোনো ভিডিও নেই')
                          : _grid(_savedVideos, 'কোনো সেভ করা ভিডিও নেই'),
                    ),
                  ],
                ),
    );
  }
}
