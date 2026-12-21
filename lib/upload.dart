import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';

List<String> extractTags(String s) {
  return RegExp(r'#([\p{L}\p{N}_]+)', unicode: true)
      .allMatches(s)
      .map((m) => m.group(1)!.toLowerCase())
      .toSet()
      .toList();
}

class UploadScreen extends StatefulWidget {
  final VoidCallback onDone;
  const UploadScreen({super.key, required this.onDone});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  static const _maxBytes = 50 * 1024 * 1024;
  static const _cats = [
    ['For You', 'for_you'],
    ['STEM', 'stem'],
    ['Community', 'community'],
  ];
  final _caption = TextEditingController();
  final _location = TextEditingController();
  final _sound = TextEditingController();
  String _category = 'for_you';
  int _duration = 60;
  XFile? _file;
  bool _busy = false;

  void _msg(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pick(ImageSource source) async {
    final f = await ImagePicker().pickVideo(
        source: source, maxDuration: Duration(seconds: _duration));
    if (f != null) setState(() => _file = f);
  }

  Future<void> _upload() async {
    final f = _file;
    if (f == null) return;
    final size = await f.length();
    if (size > _maxBytes) {
      _msg('ভিডিওটা ৫০ MB-এর বেশি। ছোট বা কম সময়ের ভিডিও বেছে নিন');
      return;
    }
    setState(() => _busy = true);
    try {
      final uid = supabase.auth.currentUser!.id;
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.mp4';
      await supabase.storage.from('videos').upload(
            path,
            File(f.path),
            fileOptions: const FileOptions(contentType: 'video/mp4'),
          );
      final url = supabase.storage.from('videos').getPublicUrl(path);
      final loc = _location.text.trim();
      await supabase.from('videos').insert({
        'user_id': uid,
        'video_url': url,
        'caption': _caption.text.trim(),
        'category': _category,
        'location': loc.isEmpty ? null : loc,
        'sound_name': _sound.text.trim().isEmpty ? null : _sound.text.trim(),
        'hashtags': extractTags(_caption.text),
      });
      _caption.clear();
      _location.clear();
      _sound.clear();
      setState(() => _file = null);
      _msg('আপলোড হয়েছে!');
      widget.onDone();
    } catch (e) {
      _msg('আপলোড হয়নি। ইন্টারনেট ও ভিডিওর সাইজ দেখুন');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ListView(
          children: [
            const Text('New video',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            const Text('Duration'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('15s'),
                  selected: _duration == 15,
                  onSelected: (_) => setState(() => _duration = 15),
                ),
                ChoiceChip(
                  label: const Text('60s'),
                  selected: _duration == 60,
                  onSelected: (_) => setState(() => _duration = 60),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.videocam),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.video_library),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
                'Camera চাপলে ফোনের নিজস্ব ক্যামেরা খুলবে। সামনে/পেছনের ক্যামেরা বদল আর ফ্ল্যাশের বাটন সেই ক্যামেরা স্ক্রিনেই পাবেন।',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 16),
            if (_file != null)
              ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: Text(_file!.name, overflow: TextOverflow.ellipsis),
                subtitle: const Text('ভিডিও বাছাই হয়েছে'),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _caption,
              maxLength: 150,
              decoration: const InputDecoration(
                  labelText: 'Caption', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _location,
              maxLength: 60,
              decoration: const InputDecoration(
                  labelText: 'Location (optional)',
                  prefixIcon: Icon(Icons.place),
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _sound,
              maxLength: 60,
              decoration: const InputDecoration(
                  labelText: 'Sound name (optional)',
                  prefixIcon: Icon(Icons.music_note),
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            const Text('Category'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final c in _cats)
                  ChoiceChip(
                    label: Text(c[0]),
                    selected: _category == c[1],
                    onSelected: (_) => setState(() => _category = c[1]),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: (_file == null || _busy) ? null : _upload,
              child: Text(_busy ? 'আপলোড হচ্ছে...' : 'Post'),
            ),
            const SizedBox(height: 12),
            Text('সর্বোচ্চ ৫০ MB ও $_duration সেকেন্ড',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
