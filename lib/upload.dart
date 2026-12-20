import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'config.dart';

class UploadScreen extends StatefulWidget {
  final VoidCallback onDone;
  const UploadScreen({super.key, required this.onDone});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen>
    with SingleTickerProviderStateMixin {
  static const _maxBytes = 50 * 1024 * 1024;
  static const _accent = Color(0xFF7C4DFF);
  static const _accent2 = Color(0xFFFF4D8D);

  static const _cats = [
    ['For You', 'for_you', Icons.auto_awesome],
    ['STEM', 'stem', Icons.science],
    ['Community', 'community', Icons.groups],
  ];
  static const _privacies = [
    ['public', 'সবাই', 'যে কেউ দেখতে পাবে', Icons.public],
    ['followers', 'ফলোয়ার', 'শুধু যারা আপনাকে ফলো করে', Icons.people],
    ['private', 'শুধু আমি', 'শুধু আপনি দেখতে পাবেন', Icons.lock],
  ];
  static const _tags = [
    '#fyp',
    '#stem',
    '#science',
    '#learn',
    '#community',
    '#funny',
    '#tech',
  ];

  final _caption = TextEditingController();
  final _location = TextEditingController();
  String _category = 'for_you';
  String _privacy = 'public';
  bool _allowComments = true;
  int _duration = 60;

  XFile? _file;
  XFile? _cover;
  VideoPlayerController? _vc;

  bool _busy = false;
  double _progress = 0;
  String _step = '';

  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    _vc?.dispose();
    _caption.dispose();
    _location.dispose();
    super.dispose();
  }

  void _msg(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // ---------- ভিডিও বাছাই ----------
  Future<void> _pick(ImageSource source) async {
    final f = await ImagePicker().pickVideo(
        source: source, maxDuration: Duration(seconds: _duration));
    if (f != null) await _setVideo(f);
  }

  Future<void> _setVideo(XFile f) async {
    final c = VideoPlayerController.file(File(f.path));
    try {
      await c.initialize();
    } catch (_) {
      await c.dispose();
      _msg('ভিডিওটা চালানো যাচ্ছে না। অন্য ভিডিও বেছে নিন');
      return;
    }
    if (c.value.duration.inSeconds > _duration + 1) {
      await c.dispose();
      _msg('ভিডিওটা $_duration সেকেন্ডের বেশি লম্বা। ছোট ভিডিও বেছে নিন');
      return;
    }
    if (!mounted) {
      await c.dispose();
      return;
    }
    await c.setLooping(true);
    final old = _vc;
    setState(() {
      _vc = c;
      _file = f;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    c.play();
  }

  void _removeVideo() {
    final old = _vc;
    setState(() {
      _vc = null;
      _file = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  Future<void> _pickCover() async {
    final f = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1080, imageQuality: 85);
    if (f != null) setState(() => _cover = f);
  }

  void _addTag(String t) {
    final cur = _caption.text;
    if (cur.contains(t)) return;
    final next = cur.isEmpty ? '$t ' : '${cur.trimRight()} $t ';
    if (next.length > 150) {
      _msg('ক্যাপশন ১৫০ অক্ষরের বেশি হবে না');
      return;
    }
    _caption.text = next;
    _caption.selection = TextSelection.collapsed(offset: next.length);
    setState(() {});
  }

  // ---------- আপলোড ----------
  Future<void> _upload() async {
    final f = _file;
    final vc = _vc;
    if (f == null || vc == null) return;
    if (vc.value.duration.inSeconds > _duration + 1) {
      _msg('ভিডিওটা $_duration সেকেন্ডের বেশি লম্বা। ১৫s/৬০s বদলান বা ছোট ভিডিও নিন');
      return;
    }
    final size = await f.length();
    if (size > _maxBytes) {
      _msg('ভিডিওটা ৫০ MB-এর বেশি। ছোট বা কম সময়ের ভিডিও বেছে নিন');
      return;
    }
    vc.pause();
    setState(() {
      _busy = true;
      _progress = 0.1;
      _step = 'ভিডিও আপলোড হচ্ছে...';
    });
    try {
      final uid = supabase.auth.currentUser!.id;
      final ts = DateTime.now().millisecondsSinceEpoch;

      final path = '$uid/$ts.mp4';
      await supabase.storage.from('videos').upload(
            path,
            File(f.path),
            fileOptions: const FileOptions(contentType: 'video/mp4'),
          );
      final url = supabase.storage.from('videos').getPublicUrl(path);
      if (mounted) setState(() => _progress = 0.7);

      String? thumbUrl;
      final cover = _cover;
      if (cover != null) {
        if (mounted) setState(() => _step = 'কভার আপলোড হচ্ছে...');
        final isPng = cover.path.toLowerCase().endsWith('.png');
        final ext = isPng ? 'png' : 'jpg';
        final cpath = '$uid/thumb_$ts.$ext';
        await supabase.storage.from('avatars').upload(
              cpath,
              File(cover.path),
              fileOptions:
                  FileOptions(contentType: isPng ? 'image/png' : 'image/jpeg'),
            );
        thumbUrl = supabase.storage.from('avatars').getPublicUrl(cpath);
      }
      if (mounted) {
        setState(() {
          _progress = 0.9;
          _step = 'সেভ হচ্ছে...';
        });
      }

      final loc = _location.text.trim();
      await supabase.from('videos').insert({
        'user_id': uid,
        'video_url': url,
        'caption': _caption.text.trim(),
        'category': _category,
        'location': loc.isEmpty ? null : loc,
        'privacy': _privacy,
        'allow_comments': _allowComments,
        if (thumbUrl != null) 'thumbnail_url': thumbUrl,
      });

      if (mounted) setState(() => _progress = 1);
      _caption.clear();
      _location.clear();
      _removeVideo();
      if (mounted) {
        setState(() {
          _cover = null;
          _privacy = 'public';
          _allowComments = true;
        });
      }
      _msg('আপলোড হয়েছে!');
      widget.onDone();
    } catch (e) {
      _msg('আপলোড হয়নি: $e');
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _progress = 0;
        _step = '';
      });
    }
  }

  // ---------- ডিজাইনের ছোট অংশ ----------
  Widget _panel({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2C2C36), Color(0xFF1A1A21)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white12),
        boxShadow: const [
          BoxShadow(
              color: Colors.black54, blurRadius: 18, offset: Offset(0, 10)),
          BoxShadow(color: Colors.white10, blurRadius: 1, offset: Offset(0, -1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient:
                      const LinearGradient(colors: [_accent, _accent2]),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Text(title,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _pill(String label, bool selected, VoidCallback onTap,
      {IconData? icon}) {
    return _Press(
      onTap: _busy ? null : onTap,
      child: AnimatedScale(
        scale: selected ? 1.07 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          gradient: selected
              ? const LinearGradient(colors: [_accent, _accent2])
              : null,
          color: selected ? null : Colors.black26,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: selected ? Colors.transparent : Colors.white24),
          boxShadow: selected
              ? [
                  BoxShadow(
                      color: _accent.withAlpha(110),
                      blurRadius: 10,
                      offset: const Offset(0, 4))
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Text(label,
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
          ],
        ),
      ),
      ),
    );
  }

  InputDecoration _input(String label, {IconData? icon}) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white60),
      counterStyle: const TextStyle(color: Colors.white38),
      prefixIcon: icon == null ? null : Icon(icon, color: Colors.white54),
      filled: true,
      fillColor: Colors.black26,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _accent, width: 1.5)),
    );
  }

  Widget _videoPanel() {
    final vc = _vc;
    return _panel(
      icon: Icons.movie,
      title: 'ভিডিও',
      child: Column(
        children: [
          if (vc != null && vc.value.isInitialized) ...[
            Center(
              child: _Tilt(
                child: Container(
                width: 190,
                height: 290,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                        color: _accent.withAlpha(90),
                        blurRadius: 22,
                        offset: const Offset(0, 10)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: GestureDetector(
                    onTap: () => setState(() {
                      vc.value.isPlaying ? vc.pause() : vc.play();
                    }),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(color: Colors.black),
                        FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: vc.value.size.width,
                            height: vc.value.size.height,
                            child: VideoPlayer(vc),
                          ),
                        ),
                        if (!vc.value.isPlaying)
                          const Center(
                            child: Icon(Icons.play_circle_fill,
                                size: 56, color: Colors.white70),
                          ),
                        Positioned(
                          right: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('${vc.value.duration.inSeconds}s',
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ),
            ),
            const SizedBox(height: 8),
            const Center(
              child: Text('ভিডিওতে চাপলে চলবে/থামবে, ডানে-বামে টানলে ঘুরবে',
                  style: TextStyle(color: Colors.white38, fontSize: 12)),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: _busy ? null : _removeVideo,
                icon: const Icon(Icons.delete_outline, color: Colors.white70),
                label: const Text('সরিয়ে অন্য ভিডিও নিন',
                    style: TextStyle(color: Colors.white70)),
              ),
            ),
          ] else ...[
            Container(
              height: 120,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.video_call, size: 38, color: Colors.white38),
                  SizedBox(height: 6),
                  Text('এখনো ভিডিও বাছাই হয়নি',
                      style: TextStyle(color: Colors.white54)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _bigButton(Icons.videocam, 'Camera',
                    _busy ? null : () => _pick(ImageSource.camera)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _bigButton(Icons.video_library, 'Gallery',
                    _busy ? null : () => _pick(ImageSource.gallery)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
              'Camera চাপলে ফোনের নিজস্ব ক্যামেরা খুলবে। সামনে/পেছনের ক্যামেরা বদল আর ফ্ল্যাশের বাটন সেই ক্যামেরা স্ক্রিনেই পাবেন।',
              style: TextStyle(fontSize: 12, color: Colors.white38)),
        ],
      ),
    );
  }

  Widget _bigButton(IconData icon, String label, VoidCallback? onTap) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: _Press(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3A3A47), Color(0xFF26262F)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
            boxShadow: const [
              BoxShadow(
                  color: Colors.black54, blurRadius: 8, offset: Offset(0, 5)),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 8),
              Text(label,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _durationPanel() {
    return _panel(
      icon: Icons.timer,
      title: 'সর্বোচ্চ দৈর্ঘ্য',
      child: Row(
        children: [
          _pill('15s', _duration == 15, () => setState(() => _duration = 15)),
          const SizedBox(width: 10),
          _pill('60s', _duration == 60, () => setState(() => _duration = 60)),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('সর্বোচ্চ ৫০ MB',
                style: TextStyle(color: Colors.white38, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _coverPanel() {
    final cover = _cover;
    return _panel(
      icon: Icons.image,
      title: 'কভার ছবি (ঐচ্ছিক)',
      child: Row(
        children: [
          _Press(
            onTap: _busy ? null : _pickCover,
            child: Container(
              width: 80,
              height: 110,
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white24),
                boxShadow: const [
                  BoxShadow(
                      color: Colors.black45,
                      blurRadius: 10,
                      offset: Offset(0, 5)),
                ],
              ),
              child: cover == null
                  ? const Icon(Icons.add_photo_alternate,
                      color: Colors.white54, size: 30)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.file(File(cover.path), fit: BoxFit.cover),
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('গ্যালারি থেকে একটা ছবি বেছে কভার বানান।',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 8),
                if (cover != null)
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _cover = null),
                    child: const Text('কভার সরান',
                        style: TextStyle(color: Colors.white70)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailsPanel() {
    return _panel(
      icon: Icons.edit_note,
      title: 'বিবরণ',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _caption,
            maxLength: 150,
            maxLines: 3,
            minLines: 2,
            enabled: !_busy,
            style: const TextStyle(color: Colors.white),
            decoration: _input('Caption'),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _tags)
                _Press(
                  onTap: _busy ? null : () => _addTag(t),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Text(t,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _location,
            maxLength: 60,
            enabled: !_busy,
            style: const TextStyle(color: Colors.white),
            decoration: _input('Location (optional)', icon: Icons.place),
          ),
        ],
      ),
    );
  }

  Widget _categoryPanel() {
    return _panel(
      icon: Icons.category,
      title: 'ক্যাটাগরি',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in _cats)
            _pill(c[0] as String, _category == c[1],
                () => setState(() => _category = c[1] as String),
                icon: c[2] as IconData),
        ],
      ),
    );
  }

  Widget _privacyPanel() {
    return _panel(
      icon: Icons.shield,
      title: 'কে দেখতে পারবে',
      child: Column(
        children: [
          for (final p in _privacies)
            _Press(
              onTap: _busy ? null : () => setState(() => _privacy = p[0] as String),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _privacy == p[0]
                      ? _accent.withAlpha(50)
                      : Colors.black26,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: _privacy == p[0] ? _accent : Colors.white12,
                      width: _privacy == p[0] ? 1.6 : 1),
                ),
                child: Row(
                  children: [
                    Icon(p[3] as IconData, color: Colors.white70),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p[1] as String,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600)),
                          Text(p[2] as String,
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 12)),
                        ],
                      ),
                    ),
                    Icon(
                      _privacy == p[0]
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: _privacy == p[0] ? _accent : Colors.white38,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _optionsPanel() {
    return _panel(
      icon: Icons.tune,
      title: 'অপশন',
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _allowComments,
        activeColor: _accent,
        onChanged: _busy ? null : (v) => setState(() => _allowComments = v),
        title: const Text('কমেন্ট চালু',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        subtitle: const Text('বন্ধ করলে কেউ কমেন্ট করতে পারবে না',
            style: TextStyle(color: Colors.white54, fontSize: 12)),
      ),
    );
  }

  Widget _postButton() {
    final enabled = _file != null && !_busy;
    return Column(
      children: [
        if (_busy) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _progress),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOut,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                color: _accent,
                backgroundColor: Colors.white12,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('$_step  ${(_progress * 100).round()}%',
              style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 12),
        ],
        AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) {
            final glow = enabled ? 12 + 16 * _pulse.value : 6.0;
            return Opacity(
              opacity: enabled ? 1 : 0.45,
              child: _Press(
                onTap: enabled ? _upload : null,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient:
                        const LinearGradient(colors: [_accent, _accent2]),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                          color: _accent.withAlpha(120),
                          blurRadius: glow,
                          offset: const Offset(0, 8)),
                    ],
                  ),
                  child: Text(_busy ? 'আপলোড হচ্ছে...' : 'Post',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 14),
            child: Text('New video',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          for (final e in [
            _durationPanel(),
            _videoPanel(),
            _coverPanel(),
            _detailsPanel(),
            _categoryPanel(),
            _privacyPanel(),
            _optionsPanel(),
          ].asMap().entries)
            _Appear(index: e.key, child: e.value),
          _Appear(index: 7, child: _postButton()),
        ],
      ),
    );
  }
}

/// ঢোকার সময় নিচ থেকে 3D কার্ডের মতো উঠে আসে।
class _Appear extends StatelessWidget {
  final int index;
  final Widget child;
  const _Appear({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + index * 110),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, t, child) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 50 * (1 - t)),
            child: Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..rotateX(0.6 * (1 - t)),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// চাপলে বাটন নিচে বসে যায় (ছোট হয়), ছাড়লে ফিরে আসে।
class _Press extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _Press({required this.child, this.onTap});

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.93 : 1,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// ডানে-বামে টানলে 3D-তে ঘোরে, ছাড়লে স্প্রিংয়ের মতো ফিরে আসে।
class _Tilt extends StatefulWidget {
  final Widget child;
  const _Tilt({required this.child});

  @override
  State<_Tilt> createState() => _TiltState();
}

class _TiltState extends State<_Tilt> {
  double _y = 0;
  bool _dragging = false;

  void _release() => setState(() {
        _y = 0;
        _dragging = false;
      });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: (d) => setState(() {
        _dragging = true;
        _y = (_y + d.delta.dx * 0.012).clamp(-0.7, 0.7);
      }),
      onHorizontalDragEnd: (_) => _release(),
      onHorizontalDragCancel: _release,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: _y),
        duration: Duration(milliseconds: _dragging ? 60 : 600),
        curve: _dragging ? Curves.linear : Curves.elasticOut,
        child: widget.child,
        builder: (context, v, child) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(v),
          child: child,
        ),
      ),
    );
  }
}
