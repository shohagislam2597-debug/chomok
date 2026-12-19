import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';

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
  String _category = 'for_you';
  XFile? _file;
  bool _busy = false;

  void _msg(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pick(ImageSource source) async {
    final f = await ImagePicker()
        .pickVideo(source: source, maxDuration: const Duration(seconds: 60));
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
      });
      _caption.clear();
      _location.clear();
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
            const SizedBox(height: 20),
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
            const Text('সর্বোচ্চ ৫০ MB ও ৬০ সেকেন্ড',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
