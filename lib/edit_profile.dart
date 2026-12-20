import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';

class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> profile;
  const EditProfileScreen({super.key, required this.profile});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _name;
  late final TextEditingController _username;
  late final TextEditingController _bio;
  String? _avatarUrl;
  XFile? _newAvatar;
  XFile? _newCover;
  String? _coverUrl;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
        text: (widget.profile['display_name'] ?? '') as String);
    _username =
        TextEditingController(text: (widget.profile['username'] ?? '') as String);
    _bio = TextEditingController(text: (widget.profile['bio'] ?? '') as String);
    _avatarUrl = widget.profile['avatar_url'] as String?;
    _coverUrl = widget.profile['cover_url'] as String?;
  }

  void _msg(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pickAvatar() async {
    final f = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (f != null) setState(() => _newAvatar = f);
  }

  Future<void> _pickCover() async {
    final f = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (f != null) setState(() => _newCover = f);
  }

  Future<void> _save() async {
    final uid = supabase.auth.currentUser!.id;
    final uname = _username.text.trim();
    if (uname.isEmpty) {
      _msg('ইউজারনেম খালি রাখা যাবে না');
      return;
    }
    setState(() => _busy = true);
    try {
      String? avatarUrl = _avatarUrl;
      if (_newAvatar != null) {
        final path = '$uid/avatar.jpg';
        await supabase.storage.from('avatars').upload(
              path,
              File(_newAvatar!.path),
              fileOptions: const FileOptions(
                  upsert: true, contentType: 'image/jpeg'),
            );
        final base = supabase.storage.from('avatars').getPublicUrl(path);
        avatarUrl = '$base?v=${DateTime.now().millisecondsSinceEpoch}';
      }
      await supabase.from('profiles').update({
        'display_name': _name.text.trim(),
        'username': uname,
        'bio': _bio.text.trim(),
        if (avatarUrl != null) 'avatar_url': avatarUrl,
      }).eq('id', uid);
      if (_newCover != null) {
        try {
          final cpath = '$uid/cover.jpg';
          await supabase.storage.from('avatars').upload(
                cpath,
                File(_newCover!.path),
                fileOptions:
                    const FileOptions(upsert: true, contentType: 'image/jpeg'),
              );
          final cbase = supabase.storage.from('avatars').getPublicUrl(cpath);
          await supabase.from('profiles').update({
            'cover_url': '$cbase?v=${DateTime.now().millisecondsSinceEpoch}'
          }).eq('id', uid);
        } catch (_) {
          _msg('কভার ছবি সেভ হয়নি (SQL চালিয়েছেন কি?)');
        }
      }
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        _msg('এই ইউজারনেম আগে থেকেই নেওয়া আছে');
      } else {
        _msg('সেভ হয়নি: ${e.message}');
      }
    } catch (e) {
      _msg('সেভ হয়নি। আবার চেষ্টা করুন');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? '...' : 'Save',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          GestureDetector(
            onTap: _pickCover,
            child: Container(
              height: 130,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.grey.shade900,
                borderRadius: BorderRadius.circular(14),
                image: _newCover != null
                    ? DecorationImage(
                        image: FileImage(File(_newCover!.path)),
                        fit: BoxFit.cover)
                    : (_coverUrl != null && _coverUrl!.isNotEmpty
                        ? DecorationImage(
                            image: NetworkImage(_coverUrl!), fit: BoxFit.cover)
                        : null),
              ),
              child: const Center(
                child: Chip(
                  avatar: Icon(Icons.image_outlined, size: 18),
                  label: Text('কভার ছবি বদলান'),
                ),
              ),
            ),
          ),
          Center(
            child: GestureDetector(
              onTap: _pickAvatar,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  CircleAvatar(
                    radius: 48,
                    backgroundImage: _newAvatar != null
                        ? FileImage(File(_newAvatar!.path))
                        : (_avatarUrl != null
                            ? NetworkImage(_avatarUrl!)
                            : null) as ImageProvider?,
                    child: (_newAvatar == null && _avatarUrl == null)
                        ? Text(
                            _username.text.isEmpty
                                ? '?'
                                : _username.text[0].toUpperCase(),
                            style: const TextStyle(fontSize: 32))
                        : null,
                  ),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                        color: Colors.pinkAccent, shape: BoxShape.circle),
                    child: const Icon(Icons.camera_alt,
                        size: 18, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _name,
            maxLength: 40,
            decoration: const InputDecoration(
                labelText: 'নাম', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _username,
            maxLength: 30,
            decoration: const InputDecoration(
                labelText: 'ইউজারনেম',
                prefixText: '@',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bio,
            maxLength: 150,
            maxLines: 3,
            decoration: const InputDecoration(
                labelText: 'Bio', border: OutlineInputBorder()),
          ),
        ],
      ),
    );
  }
}
