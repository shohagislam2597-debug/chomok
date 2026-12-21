import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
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
  Map<String, Map<String, bool>> _prefs = {};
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
      final pr = await supabase
          .from('chat_prefs')
          .select('conversation_id, pinned, muted')
          .eq('user_id', me);
      _prefs = {
        for (final p in (pr as List))
          p['conversation_id'] as String: {
            'pinned': p['pinned'] as bool,
            'muted': p['muted'] as bool,
          }
      };
      final pinned = _convos.where((c) => _prefs[c['id']]?['pinned'] == true);
      final rest = _convos.where((c) => _prefs[c['id']]?['pinned'] != true);
      _convos = [...pinned, ...rest];
    } catch (e) {
      _error = 'মেসেজ লোড করা যায়নি\n$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _setPref(String cid, {bool? pinned, bool? muted}) async {
    final me = supabase.auth.currentUser!.id;
    final cur = _prefs[cid] ?? {'pinned': false, 'muted': false};
    final next = {
      'pinned': pinned ?? cur['pinned']!,
      'muted': muted ?? cur['muted']!,
    };
    try {
      await supabase.from('chat_prefs').upsert({
        'user_id': me,
        'conversation_id': cid,
        'pinned': next['pinned'],
        'muted': next['muted'],
      });
    } catch (_) {}
    await _load();
  }

  void _showPrefs(Map<String, dynamic> c) {
    final cid = c['id'] as String;
    final cur = _prefs[cid] ?? {'pinned': false, 'muted': false};
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF191919),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(cur['pinned']! ? Icons.push_pin : Icons.push_pin_outlined),
              title: Text(cur['pinned']! ? 'Unpin' : 'Pin to top'),
              onTap: () {
                Navigator.pop(ctx);
                _setPref(cid, pinned: !cur['pinned']!);
              },
            ),
            ListTile(
              leading: Icon(cur['muted']! ? Icons.volume_up : Icons.volume_off),
              title: Text(cur['muted']! ? 'Unmute' : 'Mute'),
              subtitle: const Text('নোটিফিকেশন বন্ধ (push notification আসার পর কার্যকর হবে)'),
              onTap: () {
                Navigator.pop(ctx);
                _setPref(cid, muted: !cur['muted']!);
              },
            ),
          ],
        ),
      ),
    );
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
              onLongPress: () => _showPrefs(c),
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
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(time,
                            style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_prefs[c['id']]?['muted'] == true)
                              const Icon(Icons.volume_off, size: 14, color: Colors.grey),
                            if (_prefs[c['id']]?['pinned'] == true)
                              const Icon(Icons.push_pin, size: 14, color: Colors.grey),
                          ],
                        ),
                      ],
                    ),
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

class _Theme {
  final String name;
  final Color bg1, bg2, mine1, mine2;
  const _Theme(this.name, this.bg1, this.bg2, this.mine1, this.mine2);
}

const _themes = [
  _Theme('Pink', Color(0xFF0B0B12), Color(0xFF1E0A1A), Color(0xFFFF4D8D), Color(0xFFFE2C55)),
  _Theme('Ocean', Color(0xFF050B1A), Color(0xFF0A2A44), Color(0xFF2BD4FF), Color(0xFF3A6BFF)),
  _Theme('Forest', Color(0xFF06140B), Color(0xFF0F3B25), Color(0xFF3DDC84), Color(0xFF1FA06A)),
  _Theme('Sunset', Color(0xFF1A0A05), Color(0xFF4A1A0A), Color(0xFFFFA64D), Color(0xFFFF5E62)),
];

String _clock(String? iso) {
  if (iso == null) return '';
  try {
    final t = DateTime.parse(iso).toLocal();
    int h = t.hour % 12;
    if (h == 0) h = 12;
    final ap = t.hour < 12 ? 'AM' : 'PM';
    return '$h:${t.minute.toString().padLeft(2, '0')} $ap';
  } catch (_) {
    return '';
  }
}

const _quickEmojis = ['❤️', '😂', '😮', '😢', '👍', '🔥'];
const _stickerEmojis = ['❤️', '😂', '😍', '👍', '🔥', '😢', '😮', '🎉'];

class _TypingDots extends StatefulWidget {
  const _TypingDots({super.key});

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < 3; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.3 +
                    0.7 *
                        ((math.sin(_c.value * 2 * math.pi - i * 0.9) + 1) / 2)),
              ),
            ),
        ],
      ),
    );
  }
}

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

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final _ctrl = TextEditingController();
  final ItemScrollController _itemScroll = ItemScrollController();
  late final String _me = supabase.auth.currentUser!.id;
  late final AnimationController _bg =
      AnimationController(vsync: this, duration: const Duration(seconds: 10))
        ..repeat(reverse: true);

  List<Map<String, dynamic>> _messages = [];
  Map<String, List<Map<String, dynamic>>> _reactions = {};
  Set<String> _hidden = {};
  final Set<String> _shown = {};
  bool _firstLoad = true;
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  Timer? _reactTimer, _statusTimer, _typingOffTimer, _hlTimer;
  RealtimeChannel? _typingCh;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _otherTyping = false;
  Map<String, dynamic>? _replyTo;
  String? _otherLastSeen, _otherAvatar;
  bool _showEmoji = false;
  String? _dragId;
  double _dragX = 0;
  String? _highlightId;
  String? _editingId;
  int _lastCount = -1;
  int _themeIdx = 0;

  _Theme get _theme => _themes[_themeIdx];

  @override
  void initState() {
    super.initState();
    _loadHidden();
    _loadOtherStatus();
    _sub = supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at', ascending: true)
        .listen((data) {
      if (!mounted) return;
      final visible = data.where((m) => !_hidden.contains(m['id'])).toList();
      if (_firstLoad) {
        _shown.addAll(visible.map((m) => m['id'] as String));
        _firstLoad = false;
      }
      setState(() => _messages = visible);
      _markSeen();
      _loadReactions();
    });
    _typingCh = supabase
        .channel('typing-${widget.conversationId}')
        .onBroadcast(event: 'typing', callback: (payload) {
      final inner = payload['payload'] is Map ? payload['payload'] as Map : payload;
      final user = inner['user'];
      if (user == null || user == _me || !mounted) return;
      setState(() => _otherTyping = true);
      _typingOffTimer?.cancel();
      _typingOffTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _otherTyping = false);
      });
    }).subscribe();
    _reactTimer =
        Timer.periodic(const Duration(seconds: 8), (_) => _loadReactions());
    _statusTimer =
        Timer.periodic(const Duration(seconds: 20), (_) => _loadOtherStatus());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _reactTimer?.cancel();
    _statusTimer?.cancel();
    _typingOffTimer?.cancel();
    _hlTimer?.cancel();
    if (_typingCh != null) supabase.removeChannel(_typingCh!);
    _bg.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadHidden() async {
    try {
      final rows = await supabase
          .from('message_hidden')
          .select('message_id')
          .eq('user_id', _me);
      _hidden = (rows as List).map((r) => r['message_id'] as String).toSet();
      if (mounted) {
        setState(() => _messages =
            _messages.where((m) => !_hidden.contains(m['id'])).toList());
      }
    } catch (_) {}
  }

  Future<void> _loadReactions() async {
    if (_messages.isEmpty) return;
    try {
      final ids = _messages.map((m) => m['id'] as String).toList();
      final rows = await supabase
          .from('message_reactions')
          .select('message_id, user_id, emoji')
          .inFilter('message_id', ids);
      final map = <String, List<Map<String, dynamic>>>{};
      for (final r in (rows as List)) {
        final mid = r['message_id'] as String;
        map.putIfAbsent(mid, () => []).add(Map<String, dynamic>.from(r));
      }
      if (mounted) setState(() => _reactions = map);
    } catch (_) {}
  }

  Future<void> _markSeen() async {
    try {
      await supabase.rpc('mark_seen', params: {'cid': widget.conversationId});
    } catch (_) {}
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

  void _onTyping(String _) {
    final now = DateTime.now();
    if (now.difference(_lastTypingSent).inSeconds < 2) return;
    _lastTypingSent = now;
    _typingCh?.sendBroadcastMessage(event: 'typing', payload: {'user': _me});
  }

  bool _canEdit(Map<String, dynamic> m) {
    if (m['sender_id'] != _me || m['deleted_for_all'] == true) return false;
    try {
      final created = DateTime.parse(m['created_at'] as String).toUtc();
      return DateTime.now().toUtc().difference(created).inMinutes < 60;
    } catch (_) {
      return false;
    }
  }

  void _startEdit(Map<String, dynamic> m) {
    setState(() {
      _editingId = m['id'] as String;
      _replyTo = null;
      _ctrl.text = (m['body'] as String?) ?? '';
      _ctrl.selection = TextSelection.fromPosition(
          TextPosition(offset: _ctrl.text.length));
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    if (_editingId != null) {
      final id = _editingId!;
      _ctrl.clear();
      setState(() => _editingId = null);
      try {
        await supabase.from('messages').update({
          'body': text,
          'edited_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', id);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('এডিট করা যায়নি। ১ ঘণ্টার সময়সীমা পার হয়ে গেছে হয়তো')));
        }
      }
      return;
    }
    _ctrl.clear();
    final replyId = _replyTo?['id'];
    setState(() => _replyTo = null);
    try {
      await supabase.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _me,
        'body': text,
        'reply_to': replyId,
      });
      await supabase.from('conversations').update({
        'last_message': text,
        'last_message_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.conversationId);
    } catch (_) {}
  }

  Future<void> _toggleReaction(String mid, String emoji) async {
    final mine =
        (_reactions[mid] ?? []).where((r) => r['user_id'] == _me).toList();
    try {
      if (mine.isNotEmpty && mine.first['emoji'] == emoji) {
        await supabase
            .from('message_reactions')
            .delete()
            .eq('message_id', mid)
            .eq('user_id', _me);
      } else {
        await supabase.from('message_reactions').upsert(
            {'message_id': mid, 'user_id': _me, 'emoji': emoji});
      }
      await _loadReactions();
    } catch (_) {}
  }

  Future<void> _deleteForMe(String mid) async {
    try {
      await supabase
          .from('message_hidden')
          .insert({'user_id': _me, 'message_id': mid});
      _hidden.add(mid);
      setState(() => _messages =
          _messages.where((m) => m['id'] != mid).toList());
    } catch (_) {}
  }

  Future<void> _unsendForEveryone(String mid) async {
    try {
      await supabase
          .from('messages')
          .update({'deleted_for_all': true, 'body': ''}).eq('id', mid);
    } catch (_) {}
  }

  void _jumpTo(String id) {
    final rev = _messages.reversed.toList();
    final idx = rev.indexWhere((m) => m['id'] == id);
    if (idx < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('মূল মেসেজটি আর পাওয়া যাচ্ছে না')));
      return;
    }
    final displayIndex = rev.length - 1 - idx;
    _itemScroll.scrollTo(
      index: displayIndex,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: 0.4,
    );
    setState(() => _highlightId = id);
    _hlTimer?.cancel();
    _hlTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _highlightId = null);
    });
  }

  void _openSearch() {
    final q = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF191919),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final query = q.text.trim().toLowerCase();
          final hits = query.isEmpty
              ? <Map<String, dynamic>>[]
              : _messages
                  .where((m) =>
                      m['deleted_for_all'] != true &&
                      ((m['body'] as String?) ?? '').toLowerCase().contains(query))
                  .toList()
                  .reversed
                  .toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.7,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      controller: q,
                      autofocus: true,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                        hintText: 'মেসেজে খুঁজুন',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Expanded(
                    child: hits.isEmpty
                        ? Center(
                            child: Text(query.isEmpty
                                ? 'যে শব্দ খুঁজবেন তা লিখুন'
                                : 'কিছু পাওয়া যায়নি'))
                        : ListView.builder(
                            itemCount: hits.length,
                            itemBuilder: (_, i) {
                              final h = hits[i];
                              return ListTile(
                                leading: const Icon(Icons.chat_bubble_outline),
                                title: Text((h['body'] as String?) ?? '',
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                                subtitle: Text(_clock(h['created_at'] as String?)),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _jumpTo(h['id'] as String);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _pickTheme() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF191919),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('থিম বাছুন',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            for (int i = 0; i < _themes.length; i++)
              ListTile(
                leading: Container(
                  width: 44,
                  height: 26,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: LinearGradient(
                        colors: [_themes[i].mine1, _themes[i].mine2]),
                  ),
                ),
                title: Text(_themes[i].name),
                trailing: _themeIdx == i
                    ? const Icon(Icons.check, color: Colors.greenAccent)
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _themeIdx = i);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showActions(Map<String, dynamic> m) {
    final id = m['id'] as String;
    final mine = m['sender_id'] == _me;
    final deleted = m['deleted_for_all'] == true;
    final body = (m['body'] as String?) ?? '';
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF191919),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!deleted)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final e in _quickEmojis)
                      InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          _toggleReaction(id, e);
                        },
                        child: Text(e, style: const TextStyle(fontSize: 26)),
                      ),
                  ],
                ),
              ),
            if (!deleted)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('Reply'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _replyTo = m);
                },
              ),
            if (!deleted && body.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copy'),
                onTap: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: body));
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('কপি হয়েছে')));
                },
              ),
            if (!deleted && body.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.share),
                title: const Text('Share'),
                onTap: () {
                  Navigator.pop(ctx);
                  Share.share(body);
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete for me'),
              subtitle: const Text('শুধু আপনার inbox থেকে মুছবে'),
              onTap: () {
                Navigator.pop(ctx);
                _deleteForMe(id);
              },
            ),
            if (mine && !deleted && body.isNotEmpty)
              ListTile(
                leading: Icon(Icons.edit_outlined,
                    color: _canEdit(m) ? null : Colors.grey),
                title: Text('Edit',
                    style: TextStyle(color: _canEdit(m) ? null : Colors.grey)),
                subtitle: Text(_canEdit(m)
                    ? '১ ঘণ্টার মধ্যে এডিট করা যাবে'
                    : 'পাঠানোর ১ ঘণ্টা পার হয়ে গেছে, এডিট করা যাবে না'),
                onTap: _canEdit(m)
                    ? () {
                        Navigator.pop(ctx);
                        _startEdit(m);
                      }
                    : null,
              ),
            if (mine && !deleted)
              ListTile(
                leading: const Icon(Icons.undo, color: Colors.redAccent),
                title: const Text('Unsend for everyone',
                    style: TextStyle(color: Colors.redAccent)),
                subtitle: const Text('দুই পক্ষের চ্যাট থেকেই মুছে যাবে'),
                onTap: () {
                  Navigator.pop(ctx);
                  _unsendForEveryone(id);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _bubbleRow(List<Map<String, dynamic>> rev, int i, int lastMine) {
    final th = _theme;
    final m = rev[i];
    final id = m['id'] as String;
    final mine = m['sender_id'] == _me;
    final deleted = m['deleted_for_all'] == true;
    final body = deleted ? '' : ((m['body'] as String?) ?? '');
    final newer = i > 0 ? rev[i - 1] : null;
    final showAvatar =
        !mine && (newer == null || newer['sender_id'] != m['sender_id']);
    final animate = !_shown.contains(id);
    if (animate) _shown.add(id);
    final highlight = _highlightId == id;

    Map<String, dynamic>? quoteMsg;
    if (m['reply_to'] != null) {
      for (final x in _messages) {
        if (x['id'] == m['reply_to']) {
          quoteMsg = x;
          break;
        }
      }
    }

    final reacts = _reactions[id] ?? [];
    Widget? reactionsWidget;
    if (reacts.isNotEmpty) {
      final counts = <String, int>{};
      for (final r in reacts) {
        final e = r['emoji'] as String;
        counts[e] = (counts[e] ?? 0) + 1;
      }
      reactionsWidget = Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Wrap(
          spacing: 4,
          children: [
            for (final e in counts.entries)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.shade900,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(e.value > 1 ? '${e.key} ${e.value}' : e.key,
                    style: const TextStyle(fontSize: 12)),
              ),
          ],
        ),
      );
    }

    final bubble = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      constraints:
          BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: (mine && !deleted)
            ? LinearGradient(colors: [th.mine1, th.mine2])
            : null,
        color: (mine && !deleted)
            ? null
            : (deleted ? Colors.transparent : Colors.grey.shade800),
        border: deleted ? Border.all(color: Colors.white24) : null,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(mine ? 18 : 4),
          bottomRight: Radius.circular(mine ? 4 : 18),
        ),
        boxShadow: highlight
            ? [
                BoxShadow(
                    color: Colors.white.withOpacity(0.55),
                    blurRadius: 18,
                    spreadRadius: 2)
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (quoteMsg != null)
            GestureDetector(
              onTap: () => _jumpTo(quoteMsg!['id'] as String),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(8),
                  border: const Border(
                      left: BorderSide(color: Colors.white70, width: 3)),
                ),
                child: Text(
                  quoteMsg['deleted_for_all'] == true
                      ? 'মেসেজ'
                      : ((quoteMsg['body'] as String?) ?? ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ),
            ),
          Text(
            deleted ? 'এই মেসেজটি আনসেন্ড করা হয়েছে' : body,
            style: TextStyle(
              color: deleted ? Colors.grey : Colors.white,
              fontSize: 15,
              fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ],
      ),
    );

    final content = GestureDetector(
      onLongPress: () => _showActions(m),
      onHorizontalDragUpdate: (d) {
        if (d.delta.dx > 0 || _dragX > 0) {
          setState(() {
            _dragId = id;
            _dragX = (_dragX + d.delta.dx).clamp(0, 80).toDouble();
          });
        }
      },
      onHorizontalDragEnd: (_) {
        if (_dragX > 50) setState(() => _replyTo = m);
        setState(() {
          _dragId = null;
          _dragX = 0;
        });
      },
      child: Transform.translate(
        offset: Offset(_dragId == id ? _dragX : 0, 0),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            bubble,
            if (reactionsWidget != null) reactionsWidget,
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    [
                      _clock(m['created_at'] as String?),
                      if (m['edited_at'] != null) 'Edited',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  if (mine && !deleted) ...[
                    const SizedBox(width: 4),
                    Icon(
                      m['seen_at'] != null ? Icons.done_all : Icons.done,
                      size: 14,
                      color: m['seen_at'] != null
                          ? Colors.lightBlueAccent
                          : Colors.grey,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final row = Row(
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!mine) ...[
          SizedBox(
            width: 30,
            child: showAvatar
                ? _Avatar(
                    name: widget.otherUsername,
                    avatarUrl: _otherAvatar,
                    radius: 12)
                : null,
          ),
          const SizedBox(width: 6),
        ],
        Flexible(child: content),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: TweenAnimationBuilder<double>(
        key: ValueKey(id),
        tween: Tween(begin: animate ? 0.0 : 1.0, end: 1.0),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (ctx, v, child) {
          final angle = (1 - v) * (mine ? math.pi / 2 : -math.pi / 2);
          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(angle);
          return Opacity(
            opacity: v.clamp(0.0, 1.0),
            child: Transform(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              transform: matrix,
              child: child,
            ),
          );
        },
        child: row,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rev = _messages.reversed.toList();
    final lastMine = rev.indexWhere((m) => m['sender_id'] == _me);
    final online = isOnline(_otherLastSeen);
    final th = _theme;

    if (_messages.length != _lastCount) {
      _lastCount = _messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_itemScroll.isAttached && _messages.isNotEmpty) {
          _itemScroll.scrollTo(
            index: _messages.length - 1,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }

    final list = rev.isEmpty
        ? const Center(child: Text('এখনো কোনো মেসেজ নেই, হাই বলুন! 👋'))
        : ScrollablePositionedList.builder(
            itemScrollController: _itemScroll,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            itemCount: rev.length,
            itemBuilder: (_, j) => _bubbleRow(rev, rev.length - 1 - j, lastMine),
          );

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
                    _otherTyping ? 'টাইপ করছে...' : activeLabel(_otherLastSeen),
                    style: TextStyle(
                        fontSize: 12,
                        color: (_otherTyping || online)
                            ? Colors.greenAccent
                            : Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'খুঁজুন',
            onPressed: _openSearch,
            icon: const Icon(Icons.search),
          ),
          IconButton(
            tooltip: 'থিম',
            onPressed: _pickTheme,
            icon: const Icon(Icons.palette_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(_themeIdx),
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeInOut,
              child: list,
              builder: (ctx, fade, child) => AnimatedBuilder(
                animation: _bg,
                child: child,
                builder: (c2, ch) {
                  final t = _bg.value;
                  return Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.lerp(Colors.black, Color.lerp(th.bg1, th.bg2, t)!, fade)!,
                          Color.lerp(Colors.black, Color.lerp(th.bg2, th.bg1, t)!, fade)!,
                        ],
                      ),
                    ),
                    child: ch,
                  );
                },
              ),
            ),
          ),
          if (_otherTyping)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              child: Row(
                children: [
                  const _TypingDots(),
                  const SizedBox(width: 8),
                  Text('@${widget.otherUsername} টাইপ করছে...',
                      style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
          if (_editingId != null)
            Container(
              width: double.infinity,
              color: Colors.grey.shade900,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.edit, size: 14, color: Colors.greenAccent),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text('মেসেজ এডিট করা হচ্ছে',
                        style: TextStyle(fontSize: 12, color: Colors.greenAccent)),
                  ),
                  GestureDetector(
                    onTap: () => setState(() {
                      _editingId = null;
                      _ctrl.clear();
                    }),
                    child: const Icon(Icons.close, size: 16, color: Colors.grey),
                  ),
                ],
              ),
            ),
          if (_replyTo != null && _editingId == null)
            Container(
              width: double.infinity,
              color: Colors.grey.shade900,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Reply: ${(_replyTo!['body'] as String?) ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _replyTo = null),
                    child: const Icon(Icons.close, size: 16, color: Colors.grey),
                  ),
                ],
              ),
            ),
          if (_showEmoji)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final e in _stickerEmojis)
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
                    icon: Icon(_showEmoji
                        ? Icons.keyboard
                        : Icons.emoji_emotions_outlined),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      onChanged: _onTyping,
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
                  IconButton(onPressed: _send, icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
