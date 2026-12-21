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
  String? _coverUrl;
  XFile? _newAvatar;
  XFile? _newCover;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: (widget.profile['display_name'] ?? '') as String);
    _username = TextEditingController(text: (widget.profile['username'] ?? '') as String);
    _bio = TextEditingController(text: (widget.profile['bio'] ?? '') as String);
    _avatarUrl = widget.profile['avatar_url'] as String?;
    _coverUrl = widget.profile['cover_url'] as String?;
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _msg(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pickAvatar() async {
    final f = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (f != null) setState(() => _newAvatar = f);
  }

  Future<void> _pickCover() async {
    final f = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 85);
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
      String? coverUrl = _coverUrl;
      final v = DateTime.now().millisecondsSinceEpoch;
      if (_newAvatar != null) {
        final path = '$uid/avatar.jpg';
        await supabase.storage.from('avatars').upload(path, File(_newAvatar!.path),
            fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
        avatarUrl = '${supabase.storage.from('avatars').getPublicUrl(path)}?v=$v';
      }
      if (_newCover != null) {
        final path = '$uid/cover.jpg';
        await supabase.storage.from('avatars').upload(path, File(_newCover!.path),
            fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
        coverUrl = '${supabase.storage.from('avatars').getPublicUrl(path)}?v=$v';
      }
      await supabase.from('profiles').update({
        'display_name': _name.text.trim(),
        'username': uname,
        'bio': _bio.text.trim(),
        'avatar_url': avatarUrl,
        'cover_url': coverUrl,
      }).eq('id', uid);
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      _msg(e.code == '23505' ? 'এই ইউজারনেম আগে থেকেই নেওয়া আছে' : 'সেভ হয়নি: ${e.message}');
    } catch (_) {
      _msg('সেভ হয়নি। আবার চেষ্টা করুন');
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _editBadge() => Container(
        padding: const EdgeInsets.all(6),
        decoration: const BoxDecoration(color: Colors.pinkAccent, shape: BoxShape.circle),
        child: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
      );

  @override
  Widget build(BuildContext context) {
    final coverImage = _newCover != null
        ? FileImage(File(_newCover!.path)) as ImageProvider
        : (_coverUrl != null ? NetworkImage(_coverUrl!) : null);
    final avatarImage = _newAvatar != null
        ? FileImage(File(_newAvatar!.path)) as ImageProvider
        : (_avatarUrl != null ? NetworkImage(_avatarUrl!) : null);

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
        padding: EdgeInsets.zero,
        children: [
          SizedBox(
            height: 200,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  onTap: _pickCover,
                  child: Container(
                    height: 170,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      image: coverImage != null
                          ? DecorationImage(image: coverImage, fit: BoxFit.cover)
                          : null,
                      gradient: coverImage == null
                          ? const LinearGradient(colors: [Color(0xFFFF4D8D), Color(0xFF7C4DFF)])
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: _editBadge(),
                  ),
                ),
                Positioned(
                  left: 20,
                  bottom: 0,
                  child: GestureDetector(
                    onTap: _pickAvatar,
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 46,
                          backgroundColor: Colors.black,
                          child: CircleAvatar(
                            radius: 43,
                            backgroundImage: avatarImage,
                            child: avatarImage == null
                                ? Text(_username.text.isEmpty
                                    ? '?'
                                    : _username.text[0].toUpperCase())
                                : null,
                          ),
                        ),
                        Positioned(right: 0, bottom: 0, child: _editBadge()),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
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
          ),
        ],
      ),
    );
  }
}
