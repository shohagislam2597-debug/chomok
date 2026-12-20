import 'package:flutter/material.dart';
import 'config.dart';
import 'profile.dart';

/// mode: 'followers' = যারা userId-কে ফলো করে, 'following' = userId যাদের ফলো করে
class FollowListScreen extends StatefulWidget {
  final String userId;
  final String mode;
  final String title;
  const FollowListScreen(
      {super.key,
      required this.userId,
      required this.mode,
      required this.title});

  @override
  State<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends State<FollowListScreen> {
  late final String _me;
  List<Map<String, dynamic>> _users = [];
  Set<String> _myFollowing = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _me = supabase.auth.currentUser!.id;
    _load();
  }

  Future<void> _load() async {
    try {
      final isFollowers = widget.mode == 'followers';
      final rows = await supabase
          .from('follows')
          .select('follower_id, following_id')
          .eq(isFollowers ? 'following_id' : 'follower_id', widget.userId);
      final ids = List<Map<String, dynamic>>.from(rows)
          .map((r) =>
              (isFollowers ? r['follower_id'] : r['following_id']).toString())
          .toList();

      final mine = await supabase
          .from('follows')
          .select('following_id')
          .eq('follower_id', _me);
      _myFollowing = List<Map<String, dynamic>>.from(mine)
          .map((r) => r['following_id'].toString())
          .toSet();

      if (ids.isNotEmpty) {
        final p = await supabase
            .from('profiles')
            .select()
            .inFilter('id', ids);
        _users = List<Map<String, dynamic>>.from(p);
      }
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggle(String id) async {
    final following = _myFollowing.contains(id);
    setState(() {
      following ? _myFollowing.remove(id) : _myFollowing.add(id);
    });
    try {
      if (following) {
        await supabase
            .from('follows')
            .delete()
            .eq('follower_id', _me)
            .eq('following_id', id);
      } else {
        await supabase
            .from('follows')
            .insert({'follower_id': _me, 'following_id': id});
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          following ? _myFollowing.add(id) : _myFollowing.remove(id);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('লোড হয়নি: $_error')))
              : _users.isEmpty
                  ? Center(
                      child: Text(widget.mode == 'followers'
                          ? 'এখনো কোনো ফলোয়ার নেই'
                          : 'এখনো কাউকে ফলো করা হয়নি'))
                  : ListView.builder(
                      itemCount: _users.length,
                      itemBuilder: (_, i) {
                        final u = _users[i];
                        final id = u['id'].toString();
                        final username = (u['username'] ?? 'user').toString();
                        final display = (u['display_name'] ?? '').toString();
                        final avatar = u['avatar_url'] as String?;
                        final isMe = id == _me;
                        final following = _myFollowing.contains(id);
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundImage:
                                avatar != null ? NetworkImage(avatar) : null,
                            child: avatar == null
                                ? Text(username[0].toUpperCase())
                                : null,
                          ),
                          title: Text(display.isNotEmpty ? display : '@$username'),
                          subtitle: display.isNotEmpty ? Text('@$username') : null,
                          trailing: isMe
                              ? null
                              : following
                                  ? OutlinedButton(
                                      onPressed: () => _toggle(id),
                                      child: const Text('Following'))
                                  : FilledButton(
                                      onPressed: () => _toggle(id),
                                      child: const Text('Follow')),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => ProfileScreen(userId: id)),
                          ),
                        );
                      },
                    ),
    );
  }
}
