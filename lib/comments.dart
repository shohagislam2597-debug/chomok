import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'profile.dart';
import 'chat.dart' show timeAgoShort;

const _reactions = ['❤️', '😂', '😢', '😡', '👍', '😮'];

const _stickers = ['❤️', '😂', '🔥', '👏', '😮', '😢', '🎉', '💯'];

class CommentsSheet extends StatefulWidget {
  final String videoId;
  final String videoOwnerId;
  final VoidCallback onAdded;
  const CommentsSheet(
      {super.key,
      required this.videoId,
      required this.videoOwnerId,
      required this.onAdded});

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  List<Map<String, dynamic>> _flat = [];
  bool _loading = true;
  bool _sending = false;
  bool _showEmoji = false;
  XFile? _image;
  String? _replyToId;
  String? _replyToName;
  late final String _me;

  @override
  void initState() {
    super.initState();
    _me = supabase.auth.currentUser!.id;
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _isOwner => widget.videoOwnerId == _me;

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 8),
      ),
    );
  }

  Future<void> _load() async {
    try {
      final data = await supabase
          .from('comments')
          .select('*')
          .eq('video_id', widget.videoId)
          .order('created_at', ascending: true);
      final list = List<Map<String, dynamic>>.from(data);

      final userIds = list
          .map((c) => c['user_id']?.toString())
          .whereType<String>()
          .toSet()
          .toList();
      final commentIds = list.map((c) => c['id'].toString()).toList();

      // প্রোফাইল আলাদা করে আনা
      final profs = <String, Map<String, dynamic>>{};
      if (userIds.isNotEmpty) {
        try {
          final pd = await supabase
              .from('profiles')
              .select('*')
              .or(userIds.map((i) => 'id.eq.$i').join(','));
          for (final p in List<Map<String, dynamic>>.from(pd)) {
            profs[p['id'].toString()] = p;
          }
        } catch (e) {
          _showError('প্রোফাইল লোড হয়নি: $e');
        }
      }

      // লাইক/রিঅ্যাকশন আলাদা করে আনা
      final likesBy = <String, List<Map<String, dynamic>>>{};
      if (commentIds.isNotEmpty) {
        final filter = commentIds.map((i) => 'comment_id.eq.$i').join(',');
        List<Map<String, dynamic>> rows = [];
        try {
          final ld = await supabase
              .from('comment_likes')
              .select('user_id, comment_id, reaction')
              .or(filter);
          rows = List<Map<String, dynamic>>.from(ld);
        } catch (_) {
          // reaction কলাম না থাকলে পুরোনো পদ্ধতিতে
          try {
            final ld = await supabase
                .from('comment_likes')
                .select('user_id, comment_id')
                .or(filter);
            rows = List<Map<String, dynamic>>.from(ld);
          } catch (_) {}
        }
        for (final l in rows) {
          likesBy.putIfAbsent(l['comment_id'].toString(), () => []).add({
            'user_id': l['user_id'],
            'reaction': (l['reaction'] ?? '❤️').toString(),
          });
        }
      }

      for (final c in list) {
        c['profiles'] = profs[c['user_id']?.toString()];
        c['comment_likes'] = likesBy[c['id'].toString()] ?? <dynamic>[];
      }
      _flat = list;
    } catch (e) {
      _showError('লোড হয়নি: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _openUser(String? userId) {
    if (userId == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProfileScreen(userId: userId)),
    );
  }

  List<Map<String, dynamic>> get _topLevel {
    final top = _flat.where((c) => c['parent_id'] == null).toList();
    top.sort((a, b) {
      final pa = (a['is_pinned'] as bool?) ?? false;
      final pb = (b['is_pinned'] as bool?) ?? false;
      if (pa != pb) return pa ? -1 : 1;
      return (b['created_at'] as String).compareTo(a['created_at'] as String);
    });
    return top;
  }

  /// একটা কমেন্টের নিচের সব রিপ্লাই (রিপ্লাইয়ের রিপ্লাইসহ, যত গভীরেই হোক),
  /// সময়ের ক্রমে সমান লাইনে।
  List<Map<String, dynamic>> _threadOf(String rootId) {
    final out = <Map<String, dynamic>>[];
    final seen = <String>{rootId};
    var frontier = <String>{rootId};
    while (frontier.isNotEmpty) {
      final next = <String>{};
      for (final c in _flat) {
        final pid = c['parent_id']?.toString();
        final id = c['id'].toString();
        if (pid != null && frontier.contains(pid) && !seen.contains(id)) {
          seen.add(id);
          next.add(id);
          out.add(c);
        }
      }
      frontier = next;
    }
    out.sort((a, b) =>
        (a['created_at'] as String).compareTo(b['created_at'] as String));
    return out;
  }

  Future<void> _pickImage() async {
    final f = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 1080, imageQuality: 80);
    if (f != null) setState(() => _image = f);
  }

  void _setReply(String id, String name, {bool prefill = false}) {
    setState(() {
      _replyToId = id;
      _replyToName = name;
      if (prefill) {
        final t = '@$name ';
        _ctrl.text = t;
        _ctrl.selection = TextSelection.collapsed(offset: t.length);
      }
    });
    _focus.requestFocus();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty && _image == null) return;
    setState(() => _sending = true);
    try {
      String? imageUrl;
      if (_image != null) {
        final path = '$_me/${DateTime.now().millisecondsSinceEpoch}.jpg';
        await supabase.storage.from('comment-images').upload(
              path,
              File(_image!.path),
              fileOptions: const FileOptions(contentType: 'image/jpeg'),
            );
        imageUrl = supabase.storage.from('comment-images').getPublicUrl(path);
      }
      final row = <String, dynamic>{
        'video_id': widget.videoId,
        'user_id': _me,
        'body': text,
      };
      if (imageUrl != null) row['image_url'] = imageUrl;
      if (_replyToId != null) row['parent_id'] = _replyToId;

      await supabase.from('comments').insert(row);

      _ctrl.clear();
      if (mounted) {
        setState(() {
          _image = null;
          _replyToId = null;
          _replyToName = null;
        });
      }
      widget.onAdded();
      await _load();
    } catch (e) {
      _showError('পাঠানো যায়নি: $e');
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _setReaction(Map<String, dynamic> c, String emoji) async {
    final likes = (c['comment_likes'] as List?) ?? [];
    final idx = likes.indexWhere((l) => l['user_id'] == _me);
    final current = idx >= 0 ? (likes[idx]['reaction'] ?? '❤️') : null;
    final remove = current == emoji;
    setState(() {
      if (remove) {
        likes.removeAt(idx);
      } else if (idx >= 0) {
        likes[idx] = {'user_id': _me, 'reaction': emoji};
      } else {
        likes.add({'user_id': _me, 'reaction': emoji});
      }
      c['comment_likes'] = likes;
    });
    try {
      if (remove) {
        await supabase
            .from('comment_likes')
            .delete()
            .eq('user_id', _me)
            .eq('comment_id', c['id']);
      } else {
        await supabase.from('comment_likes').upsert(
          {'user_id': _me, 'comment_id': c['id'], 'reaction': emoji},
          onConflict: 'user_id,comment_id',
        );
      }
    } catch (e) {
      _showError('রিঅ্যাক্ট হয়নি: $e');
      _load();
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> c) => _setReaction(c, '❤️');

  void _commentMenu(Map<String, dynamic> c, String name, bool isReply) {
    final body = (c['body'] as String?) ?? '';
    final pinned = (c['is_pinned'] as bool?) ?? false;
    final canDelete = c['user_id'] == _me || _isOwner;
    showModalBottomSheet(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final e in _reactions)
                    InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _setReaction(c, e);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(e, style: const TextStyle(fontSize: 30)),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (body.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copy'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Clipboard.setData(ClipboardData(text: body));
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('কপি করা হয়েছে')));
                },
              ),
            if (body.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.ios_share),
                title: const Text('Share'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Share.share('@$name: $body');
                },
              ),
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _setReply(c['id'] as String, name, prefill: isReply);
              },
            ),
            if (_isOwner && !isReply)
              ListTile(
                leading: Icon(pinned ? Icons.push_pin_outlined : Icons.push_pin),
                title: Text(pinned ? 'Unpin' : 'Pin'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _togglePin(c);
                },
              ),
            if (canDelete)
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: Colors.redAccent),
                title: const Text('Delete',
                    style: TextStyle(color: Colors.redAccent)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _delete(c['id'] as String);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(String id) async {
    try {
      final ids = <String>[id, ..._threadOf(id).map((c) => c['id'].toString())];
      await supabase.from('comments').delete().inFilter('id', ids);
      setState(() => _flat.removeWhere((c) => ids.contains(c['id'].toString())));
    } catch (e) {
      _showError('মোছা যায়নি: $e');
    }
  }

  Future<void> _togglePin(Map<String, dynamic> c) async {
    final pinned = (c['is_pinned'] as bool?) ?? false;
    try {
      if (!pinned) {
        for (final other in _topLevel) {
          if (other['is_pinned'] == true) {
            await supabase
                .from('comments')
                .update({'is_pinned': false}).eq('id', other['id']);
          }
        }
      }
      await supabase
          .from('comments')
          .update({'is_pinned': !pinned}).eq('id', c['id']);
      await _load();
    } catch (e) {
      _showError('পিন করা যায়নি: $e');
    }
  }

  Future<void> _goToProfile(String username) async {
    try {
      final p = await supabase
          .from('profiles')
          .select('id')
          .eq('username', username)
          .maybeSingle();
      if (p == null) {
        _showError('ইউজার পাওয়া যায়নি');
        return;
      }
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ProfileScreen(userId: p['id'] as String)),
      );
    } catch (e) {
      _showError('প্রোফাইল খোলা যায়নি: $e');
    }
  }

  Widget _bodyText(String text) {
    final parts = text.split(RegExp(r'(\s+)'));
    return RichText(
      text: TextSpan(
        style: const TextStyle(color: Colors.white, fontSize: 14),
        children: parts.map((p) {
          if (p.startsWith('@') && p.length > 1) {
            final name = p.substring(1);
            return TextSpan(
              text: p,
              style: const TextStyle(
                  color: Colors.lightBlueAccent, fontWeight: FontWeight.bold),
              recognizer: TapGestureRecognizer()
                ..onTap = () => _goToProfile(name),
            );
          }
          return TextSpan(text: p);
        }).toList(),
      ),
    );
  }

  Widget _commentTile(Map<String, dynamic> c, {bool isReply = false}) {
    final p = c['profiles'] as Map?;
    final name =
        (p?['username'] ?? p?['full_name'] ?? p?['name'] ?? 'user').toString();
    final avatarUrl = (p?['avatar_url'] ?? p?['avatar'] ?? p?['photo_url']) as String?;
    final likes = (c['comment_likes'] as List?) ?? [];
    String? myReaction;
    final counts = <String, int>{};
    for (final l in likes) {
      final r = (l['reaction'] ?? '❤️').toString();
      counts[r] = (counts[r] ?? 0) + 1;
      if (l['user_id'] == _me) myReaction = r;
    }
    final topReactions = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final pinned = (c['is_pinned'] as bool?) ?? false;
    final isMine = c['user_id'] == _me;
    final canDelete = isMine || _isOwner;
    final imageUrl = c['image_url'] as String?;
    final body = (c['body'] as String?) ?? '';
    final replies =
        isReply ? <Map<String, dynamic>>[] : _threadOf(c['id'].toString());

    return Padding(
      padding: EdgeInsets.only(left: isReply ? 40 : 0, top: 10, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => _openUser(c['user_id']?.toString()),
                child: CircleAvatar(
                radius: isReply ? 14 : 18,
                backgroundImage:
                    avatarUrl != null ? NetworkImage(avatarUrl) : null,
                child: avatarUrl == null
                    ? Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                        style: const TextStyle(fontSize: 12))
                    : null,
              ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onLongPress: () => _commentMenu(c, name, isReply),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => _openUser(c['user_id']?.toString()),
                          child: Text('@$name',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        const SizedBox(width: 6),
                        Text(timeAgoShort(c['created_at'] as String?),
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 11)),
                        if (pinned) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.push_pin,
                              size: 12, color: Colors.amber),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    if (body.isNotEmpty) _bodyText(body),
                    if (imageUrl != null) ...[
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () => showDialog(
                          context: context,
                          builder: (_) => Dialog(
                            backgroundColor: Colors.black,
                            child: InteractiveViewer(
                                child: Image.network(imageUrl)),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(imageUrl,
                              height: 140, fit: BoxFit.cover),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => _toggleLike(c),
                          onLongPress: () => _commentMenu(c, name, isReply),
                          behavior: HitTestBehavior.opaque,
                          child: Row(
                            children: [
                              if (myReaction != null)
                                Text(myReaction,
                                    style: const TextStyle(fontSize: 16))
                              else
                                const Icon(Icons.favorite_border,
                                    size: 16, color: Colors.grey),
                              if (likes.isNotEmpty) ...[
                                const SizedBox(width: 4),
                                for (final e in topReactions.take(3))
                                  Text(e.key,
                                      style: const TextStyle(fontSize: 12)),
                                const SizedBox(width: 3),
                                Text('${likes.length}',
                                    style: const TextStyle(
                                        color: Colors.grey, fontSize: 12)),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        GestureDetector(
                          onTap: () => _setReply(c['id'] as String, name,
                              prefill: isReply),
                          child: const Text('Reply',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
                ),
              ),
              if (canDelete || (_isOwner && !isReply))
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_horiz,
                      size: 18, color: Colors.grey),
                  onSelected: (v) {
                    if (v == 'delete') _delete(c['id'] as String);
                    if (v == 'pin') _togglePin(c);
                  },
                  itemBuilder: (_) => [
                    if (_isOwner && !isReply)
                      PopupMenuItem(
                          value: 'pin', child: Text(pinned ? 'Unpin' : 'Pin')),
                    if (canDelete)
                      const PopupMenuItem(
                          value: 'delete', child: Text('Delete')),
                  ],
                ),
            ],
          ),
          for (final r in replies) _commentTile(r, isReply: true),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Comments',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _topLevel.isEmpty
                      ? const Center(child: Text('এখনো কোনো মন্তব্য নেই'))
                      : ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            for (final c in _topLevel) _commentTile(c)
                          ],
                        ),
            ),
            if (_replyToId != null)
              Container(
                width: double.infinity,
                color: Colors.grey.shade900,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                        child: Text('Replying to @$_replyToName',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey))),
                    GestureDetector(
                      onTap: () => setState(() {
                        _replyToId = null;
                        _replyToName = null;
                      }),
                      child:
                          const Icon(Icons.close, size: 16, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            if (_image != null)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(File(_image!.path),
                          height: 50, width: 50, fit: BoxFit.cover),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() => _image = null),
                    ),
                  ],
                ),
              ),
            if (_showEmoji)
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final e in _stickers)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: InkWell(
                          onTap: () => setState(() => _ctrl.text += e),
                          child: Text(e, style: const TextStyle(fontSize: 24)),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 4, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => setState(() => _showEmoji = !_showEmoji),
                    icon: const Icon(Icons.emoji_emotions_outlined),
                  ),
                  IconButton(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.image_outlined),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      decoration:
                          const InputDecoration(hintText: 'Add comment...'),
                    ),
                  ),
                  IconButton(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
