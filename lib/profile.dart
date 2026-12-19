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
  int _followers = 0;
  int _following = 0;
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
          .select(videoSelect)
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
      _profile = p;
      _videos = List<Map<String, dynamic>>.from(v);
      _followers = (fr as List).length;
      _following = (fg as List).length;
      _isFollowing = fr.any((f) => f['follower_id'] == _me);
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

  @override
  Widget build(BuildContext context) {
    final name = (_profile?['username'] ?? '') as String;
    return Scaffold(
      appBar: AppBar(
        title: Text(name.isEmpty ? 'প্রোফাইল' : '@$name'),
        actions: [
          if (_isMe)
            IconButton(
              tooltip: 'লগআউট',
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
                        _stat('ভিডিও', _videos.length),
                        _stat('ফলোয়ার', _followers),
                        _stat('ফলোইং', _following),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!_isMe)
                      FilledButton(
                        onPressed: _toggleFollow,
                        child: Text(_isFollowing ? 'ফলোইং' : 'ফলো করুন'),
                      ),
                    const SizedBox(height: 8),
                    const Divider(),
                    Expanded(
                      child: _videos.isEmpty
                          ? const Center(child: Text('কোনো ভিডিও নেই'))
                          : GridView.builder(
                              padding: const EdgeInsets.all(2),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 2,
                                crossAxisSpacing: 2,
                                childAspectRatio: 0.7,
                              ),
                              itemCount: _videos.length,
                              itemBuilder: (_, i) {
                                final v = _videos[i];
                                return GestureDetector(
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
                                  child: Container(
                                    color: Colors.grey.shade900,
                                    padding: const EdgeInsets.all(6),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.play_circle_outline,
                                            size: 32),
                                        const SizedBox(height: 6),
                                        Text(
                                          (v['caption'] ?? '') as String,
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
                            ),
                    ),
                  ],
                ),
    );
  }
}
