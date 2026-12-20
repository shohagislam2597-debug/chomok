import 'dart:async';
import 'package:flutter/material.dart';
import 'config.dart';
import 'people.dart';

bool isOnline(String? lastSeenAt) {
  if (lastSeenAt == null) return false;
  try {
    final t = DateTime.parse(lastSeenAt);
    return DateTime.now().toUtc().difference(t.toUtc()).inSeconds < 60;
  } catch (_) {
    return false;
  }
}

String activeLabel(String? lastSeenAt) {
  if (lastSeenAt == null) return '';
  try {
    final t = DateTime.parse(lastSeenAt).toUtc();
    final diff = DateTime.now().toUtc().difference(t);
    if (diff.inSeconds < 60) return 'Active now';
    if (diff.inMinutes < 60) return 'Active ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Active ${diff.inHours}h ago';
    return 'Active ${diff.inDays}d ago';
  } catch (_) {
    return '';
  }
}

String timeAgoShort(String? iso) {
  if (iso == null) return '';
  try {
    final t = DateTime.parse(iso).toUtc();
    final diff = DateTime.now().toUtc().difference(t);
    if (diff.inSeconds < 60) return 'এখনই';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${t.day}/${t.month}';
  } catch (_) {
    return '';
  }
}

Future<String> getOrCreateConversation(String otherId) async {
  final me = supabase.auth.currentUser!.id;
  final a = me.compareTo(otherId) < 0 ? me : otherId;
  final b = me.compareTo(otherId) < 0 ? otherId : me;
  try {
    final existing = await supabase
        .from('conversations')
        .select('id')
        .eq('user1_id', a)
        .eq('user2_id', b)
        .maybeSingle();
    if (existing != null) return existing['id'] as String;
  } catch (_) {}
  try {
    final created = await supabase
        .from('conversations')
        .insert({'user1_id': a, 'user2_id': b})
        .select('id')
        .single();
    return created['id'] as String;
  } catch (_) {
    final again = await supabase
        .from('conversations')
        .select('id')
        .eq('user1_id', a)
        .eq('user2_id', b)
        .single();
    return again['id'] as String;
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final bool online;
  final double radius;
  const _Avatar(
      {required this.name,
      required this.avatarUrl,
      this.online = false,
      this.radius = 24});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: radius,
          backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl!) : null,
          child: avatarUrl == null
              ? Text(name.isEmpty ? '?' : name[0].toUpperCase())
              : null,
        ),
        if (online)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: radius * 0.45,
              height: radius * 0.45,
              decoration: BoxDecoration(
                color: Colors.greenAccent.shade400,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class ChatListBody extends StatefulWidget {
  const ChatListBody({super.key});

  @override
  State<ChatListBody> createState() => _ChatListBodyState();
}

class _ChatListBodyState extends State<ChatListBody> {
  List<Map<String, dynamic>> _convos = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = supabase.auth.currentUser!.id;
      final data = await supabase
          .from('conversations')
          .select(
              'id, user1_id, user2_id, last_message, last_message_at, u1:profiles!user1_id(username, avatar_url, last_seen_at), u2:profiles!user2_id(username, avatar_url, last_seen_at)')
          .or('user1_id.eq.$me,user2_id.eq.$me')
          .order('last_message_at', ascending: false);
      _convos = List<Map<String, dynamic>>.from(data);
    } catch (e) {
      _error = 'মেসেজ লোড করা যায়নি\n$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!, textAlign: TextAlign.center)));
    } else if (_convos.isEmpty) {
      body = const Center(child: Text('এখনো কোনো মেসেজ নেই'));
    } else {
      final me = supabase.auth.currentUser!.id;
      body = ListView.builder(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 90),
        itemCount: _convos.length,
        itemBuilder: (_, i) {
          final c = _convos[i];
          final isUser1 = c['user1_id'] == me;
          final other = (isUser1 ? c['u2'] : c['u1']) as Map?;
          final otherId = (isUser1 ? c['user2_id'] : c['user1_id']) as String;
          final name = (other?['username'] ?? 'user') as String;
          final avatarUrl = other?['avatar_url'] as String?;
          final lastSeen = other?['last_seen_at'] as String?;
          final lastMsg = (c['last_message'] as String?) ?? '';
          final time = timeAgoShort(c['last_message_at'] as String?);
          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                        conversationId: c['id'] as String,
                        otherUserId: otherId,
                        otherUsername: name),
                  ),
                );
                _load();
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF191919),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    _Avatar(
                        name: name,
                        avatarUrl: avatarUrl,
                        online: isOnline(lastSeen),
                        radius: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('@$name',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15)),
                          const SizedBox(height: 3),
                          Text(lastMsg.isEmpty ? 'হাই বলে শুরু করুন' : lastMsg,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 13)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(time,
                        style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }
    return Stack(
      children: [
        RefreshIndicator(onRefresh: _load, child: body),
        Positioned(
          right: 16,
          bottom: 16,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const PeopleScreen())),
              child: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                      colors: [Color(0xFFFF4D8D), Color(0xFF7C4DFF)]),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 4)),
                  ],
                ),
                child: const Icon(Icons.add_comment_rounded,
                    color: Colors.white, size: 26),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

const _quickEmojis = ['❤️', '😂', '😍', '👍', '🔥', '😢', '😮', '🎉'];

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String otherUserId;
  final String otherUsername;
  const ChatScreen(
      {super.key,
      required this.conversationId,
      required this.otherUserId,
      required this.otherUsername});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;
  bool _showEmoji = false;
  String? _otherLastSeen;
  String? _otherAvatar;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
    _loadOtherStatus();
    _statusTimer =
        Timer.periodic(const Duration(seconds: 20), (_) => _loadOtherStatus());
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadOtherStatus() async {
    try {
      final p = await supabase
          .from('profiles')
          .select('last_seen_at, avatar_url')
          .eq('id', widget.otherUserId)
          .single();
      if (mounted) {
        setState(() {
          _otherLastSeen = p['last_seen_at'] as String?;
          _otherAvatar = p['avatar_url'] as String?;
        });
      }
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    _ctrl.clear();
    setState(() => _sending = true);
    final me = supabase.auth.currentUser!.id;
    try {
      await supabase.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': me,
        'body': text,
      });
      await supabase.from('conversations').update({
        'last_message': text,
        'last_message_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.conversationId);
    } catch (_) {}
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final me = supabase.auth.currentUser!.id;
    final stream = supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at');
    final online = isOnline(_otherLastSeen);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            _Avatar(
                name: widget.otherUsername,
                avatarUrl: _otherAvatar,
                online: online,
                radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('@${widget.otherUsername}',
                      style: const TextStyle(fontSize: 16)),
                  Text(
                    activeLabel(_otherLastSeen),
                    style: TextStyle(
                        fontSize: 12,
                        color: online ? Colors.greenAccent : Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: stream,
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final msgs = snap.data!;
                if (msgs.isEmpty) {
                  return const Center(
                      child: Text('এখনো কোনো মেসেজ নেই, হাই বলুন! 👋'));
                }
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (_scroll.hasClients) {
                    _scroll.jumpTo(_scroll.position.maxScrollExtent);
                  }
                });
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: msgs.length,
                  itemBuilder: (_, i) {
                    final m = msgs[i];
                    final mine = m['sender_id'] == me;
                    final showAvatar = !mine &&
                        (i == msgs.length - 1 ||
                            msgs[i + 1]['sender_id'] != m['sender_id']);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisAlignment: mine
                            ? MainAxisAlignment.end
                            : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!mine) ...[
                            SizedBox(
                              width: 28,
                              child: showAvatar
                                  ? _Avatar(
                                      name: widget.otherUsername,
                                      avatarUrl: _otherAvatar,
                                      radius: 12)
                                  : null,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                gradient: mine
                                    ? const LinearGradient(colors: [
                                        Color(0xFFFF4D8D),
                                        Color(0xFFFE2C55)
                                      ])
                                    : null,
                                color: mine ? null : Colors.grey.shade800,
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(18),
                                  topRight: const Radius.circular(18),
                                  bottomLeft:
                                      Radius.circular(mine ? 18 : 4),
                                  bottomRight:
                                      Radius.circular(mine ? 4 : 18),
                                ),
                              ),
                              child: Text(m['body'] as String,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 15)),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_showEmoji)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final e in _quickEmojis)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: InkWell(
                        onTap: () => setState(() {
                          _ctrl.text += e;
                          _ctrl.selection = TextSelection.fromPosition(
                              TextPosition(offset: _ctrl.text.length));
                        }),
                        child: Text(e, style: const TextStyle(fontSize: 26)),
                      ),
                    ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => setState(() => _showEmoji = !_showEmoji),
                    icon: Icon(
                        _showEmoji ? Icons.keyboard : Icons.emoji_emotions_outlined),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                          hintText: 'মেসেজ লিখুন...',
                          border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(24)))),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
