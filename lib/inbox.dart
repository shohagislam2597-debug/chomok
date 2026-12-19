import 'package:flutter/material.dart';
import 'config.dart';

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
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _items = await loadInboxItems();
      await supabase.from('profiles').update({
        'inbox_seen_at': DateTime.now().toUtc().toIso8601String()
      }).eq('id', supabase.auth.currentUser!.id);
      widget.onSeen();
    } catch (e) {
      _error = 'Inbox লোড করা যায়নি\n$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inbox')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center)))
              : _items.isEmpty
                  ? const Center(child: Text('এখনো কোনো নোটিফিকেশন নেই'))
                  : ListView.builder(
                      itemCount: _items.length,
                      itemBuilder: (_, i) {
                        final it = _items[i];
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
                            text =
                                '@${it['name']} comment করেছে: ${it['body']}';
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
