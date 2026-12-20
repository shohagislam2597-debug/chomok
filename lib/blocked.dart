import 'package:flutter/material.dart';
import 'config.dart';

Future<Set<String>> getBlockedEitherWayIds() async {
  final me = supabase.auth.currentUser!.id;
  try {
    final rows = await supabase
        .from('blocks')
        .select('blocker_id, blocked_id')
        .or('blocker_id.eq.$me,blocked_id.eq.$me');
    final ids = <String>{};
    for (final r in (rows as List)) {
      final a = r['blocker_id'] as String;
      final b = r['blocked_id'] as String;
      ids.add(a == me ? b : a);
    }
    return ids;
  } catch (_) {
    return {};
  }
}

Future<bool> iBlocked(String otherId) async {
  final me = supabase.auth.currentUser!.id;
  try {
    final r = await supabase
        .from('blocks')
        .select('blocker_id')
        .eq('blocker_id', me)
        .eq('blocked_id', otherId)
        .maybeSingle();
    return r != null;
  } catch (_) {
    return false;
  }
}

Future<bool> blockedByOther(String otherId) async {
  final me = supabase.auth.currentUser!.id;
  try {
    final r = await supabase
        .from('blocks')
        .select('blocker_id')
        .eq('blocker_id', otherId)
        .eq('blocked_id', me)
        .maybeSingle();
    return r != null;
  } catch (_) {
    return false;
  }
}

Future<void> blockUser(String otherId) async {
  final me = supabase.auth.currentUser!.id;
  await supabase.from('blocks').insert({'blocker_id': me, 'blocked_id': otherId});
}

Future<void> unblockUser(String otherId) async {
  final me = supabase.auth.currentUser!.id;
  await supabase
      .from('blocks')
      .delete()
      .eq('blocker_id', me)
      .eq('blocked_id', otherId);
}

class BlockedAccountsScreen extends StatefulWidget {
  const BlockedAccountsScreen({super.key});

  @override
  State<BlockedAccountsScreen> createState() => _BlockedAccountsScreenState();
}

class _BlockedAccountsScreenState extends State<BlockedAccountsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = supabase.auth.currentUser!.id;
      final data = await supabase
          .from('blocks')
          .select('blocked_id, profiles!blocked_id(username, avatar_url)')
          .eq('blocker_id', me);
      _items = List<Map<String, dynamic>>.from(data);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _unblock(String id) async {
    try {
      await unblockUser(id);
      setState(() => _items.removeWhere((e) => e['blocked_id'] == id));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked accounts')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(child: Text('আপনি কাউকে ব্লক করেননি'))
              : ListView.builder(
                  itemCount: _items.length,
                  itemBuilder: (_, i) {
                    final it = _items[i];
                    final p = it['profiles'] as Map?;
                    final name = (p?['username'] ?? 'user') as String;
                    final avatarUrl = p?['avatar_url'] as String?;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundImage:
                            avatarUrl != null ? NetworkImage(avatarUrl) : null,
                        child: avatarUrl == null
                            ? Text(name.isEmpty ? '?' : name[0].toUpperCase())
                            : null,
                      ),
                      title: Text('@$name'),
                      trailing: OutlinedButton(
                        onPressed: () => _unblock(it['blocked_id'] as String),
                        child: const Text('Unblock'),
                      ),
                    );
                  },
                ),
    );
  }
}
