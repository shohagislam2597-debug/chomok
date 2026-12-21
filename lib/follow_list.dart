import 'package:flutter/material.dart';
import 'config.dart';
import 'profile.dart';

class FollowListScreen extends StatefulWidget {
  final String userId;
  final bool followers; // true = Followers list, false = Following list
  const FollowListScreen(
      {super.key, required this.userId, required this.followers});

  @override
  State<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends State<FollowListScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final col = widget.followers ? 'follower_id' : 'following_id';
      final filterCol = widget.followers ? 'following_id' : 'follower_id';
      final rows = await supabase
          .from('follows')
          .select('$col, profiles!$col(id, username, avatar_url)')
          .eq(filterCol, widget.userId);
      _items = (rows as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.followers ? 'follower_id' : 'following_id';
    return Scaffold(
      appBar: AppBar(title: Text(widget.followers ? 'Followers' : 'Following')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Text(widget.followers
                      ? 'এখনো কেউ ফলো করেনি'
                      : 'এখনো কাউকে ফলো করা হয়নি'))
              : ListView.builder(
                  itemCount: _items.length,
                  itemBuilder: (_, i) {
                    final it = _items[i];
                    final p = (it['profiles'] as Map?) ?? {};
                    final id = (p['id'] ?? it[col]) as String;
                    final name = (p['username'] ?? 'user') as String;
                    final avatarUrl = p['avatar_url'] as String?;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundImage:
                            avatarUrl != null ? NetworkImage(avatarUrl) : null,
                        child: avatarUrl == null
                            ? Text(name.isEmpty ? '?' : name[0].toUpperCase())
                            : null,
                      ),
                      title: Text('@$name'),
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
