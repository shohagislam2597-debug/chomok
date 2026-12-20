import 'package:flutter/material.dart';
import 'config.dart';
import 'chat.dart';
import 'profile.dart';

class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _all = [];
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
          .from('profiles')
          .select('id, username, avatar_url, bio, last_seen_at')
          .neq('id', me)
          .order('username');
      _all = List<Map<String, dynamic>>.from(data);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _all
        : _all
            .where((u) =>
                ((u['username'] ?? '') as String).toLowerCase().contains(q))
            .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('People'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'ইউজারনেম দিয়ে খুঁজুন',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(child: Text('কেউ পাওয়া যায়নি'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final u = filtered[i];
                          final name = (u['username'] ?? '') as String;
                          final avatarUrl = u['avatar_url'] as String?;
                          final bio = (u['bio'] as String?) ?? '';
                          final lastSeen = u['last_seen_at'] as String?;
                          return ListTile(
                            leading: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                CircleAvatar(
                                  backgroundImage: avatarUrl != null
                                      ? NetworkImage(avatarUrl)
                                      : null,
                                  child: avatarUrl == null
                                      ? Text(name.isEmpty
                                          ? '?'
                                          : name[0].toUpperCase())
                                      : null,
                                ),
                                if (isOnline(lastSeen))
                                  Positioned(
                                    right: -1,
                                    bottom: -1,
                                    child: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: Colors.greenAccent.shade400,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: Colors.black, width: 2),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            title: Text('@$name'),
                            subtitle: bio.isNotEmpty
                                ? Text(bio,
                                    maxLines: 1, overflow: TextOverflow.ellipsis)
                                : Text(activeLabel(lastSeen),
                                    style: const TextStyle(color: Colors.grey)),
                            trailing: IconButton(
                              icon: const Icon(Icons.chat_bubble_outline),
                              onPressed: () async {
                                final convoId =
                                    await getOrCreateConversation(u['id'] as String);
                                if (!context.mounted) return;
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                        conversationId: convoId,
                                        otherUserId: u['id'] as String,
                                        otherUsername: name),
                                  ),
                                );
                              },
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      ProfileScreen(userId: u['id'] as String)),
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
