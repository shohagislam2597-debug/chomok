import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'upload_service.dart';

class _UTheme {
  final String name;
  final Color a, b;
  const _UTheme(this.name, this.a, this.b);
}

const _uthemes = [
  _UTheme('Pink', Color(0xFFFF4D8D), Color(0xFF7C4DFF)),
  _UTheme('Ocean', Color(0xFF2BD4FF), Color(0xFF3A6BFF)),
  _UTheme('Forest', Color(0xFF3DDC84), Color(0xFF1FA06A)),
  _UTheme('Sunset', Color(0xFFFFA64D), Color(0xFFFF5E62)),
];

const _categories = [
  ['For You', 'for_you'],
  ['STEM', 'stem'],
  ['Community', 'community'],
];

class UploadScreen extends StatefulWidget {
  final VoidCallback onDone;
  const UploadScreen({super.key, required this.onDone});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> with TickerProviderStateMixin {
  final _caption = TextEditingController();
  final _location = TextEditingController();
  final _sound = TextEditingController();
  late final AnimationController _bg =
      AnimationController(vsync: this, duration: const Duration(seconds: 8))
        ..repeat(reverse: true);
  late final AnimationController _flip =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final AnimationController _celebrate =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 600));

  XFile? _file;
  String _category = 'for_you';
  int _duration = 60;
  int _themeIdx = 0;
  bool _busy = false;

  _UTheme get _theme => _uthemes[_themeIdx];

  @override
  void dispose() {
    _caption.dispose();
    _location.dispose();
    _sound.dispose();
    _bg.dispose();
    _flip.dispose();
    _celebrate.dispose();
    super.dispose();
  }

  void _msg(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pick(ImageSource src) async {
    final f = await ImagePicker()
        .pickVideo(source: src, maxDuration: Duration(seconds: _duration));
    if (f != null) {
      setState(() => _file = f);
      _flip.forward(from: 0);
    }
  }

  Future<void> _post() async {
    final f = _file;
    if (f == null) return;
    setState(() => _busy = true);
    try {
      await uploadVideo(UploadRequest(
        file: f,
        caption: _caption.text.trim(),
        location: _location.text.trim(),
        sound: _sound.text.trim(),
        category: _category,
      ));
      _caption.clear();
      _location.clear();
      _sound.clear();
      setState(() => _file = null);
      _celebrate.forward(from: 0);
      _msg('আপলোড হয়েছে!');
      widget.onDone();
    } catch (e) {
      _msg(e is UploadTooBigException
          ? 'ভিডিওটা ৫০ MB-এর বেশি। ছোট ভিডিও বেছে নিন'
          : 'আপলোড হয়নি। ইন্টারনেট দেখুন');
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    final th = _theme;
    return _Press(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(colors: [th.a, th.b])
              : null,
          color: selected ? null : Colors.white10,
          borderRadius: BorderRadius.circular(20),
          boxShadow: selected
              ? [BoxShadow(color: th.a.withOpacity(0.5), blurRadius: 14)]
              : null,
        ),
        child: Text(label,
            style: TextStyle(
                fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, int max, IconData icon) {
    return TextField(
      controller: c,
      maxLength: max,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: Colors.white10,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      height: 150,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.video_call_outlined, size: 44),
          SizedBox(height: 8),
          Text('ভিডিও বাছাই করুন'),
        ],
      ),
    );
  }

  Widget _preview() {
    final th = _theme;
    return AnimatedBuilder(
      animation: _flip,
      builder: (ctx, ch) {
        final v = Curves.easeOutBack.transform(_flip.value);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY((1 - v) * math.pi / 2),
          child: ch,
        );
      },
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [th.a, th.b]),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: th.a.withOpacity(0.4), blurRadius: 18)],
        ),
        child: Row(
          children: [
            const Icon(Icons.movie_outlined, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(_file!.name,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            IconButton(
              onPressed: () => setState(() => _file = null),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = _theme;
    return Stack(
      children: [
        Positioned.fill(
          child: TweenAnimationBuilder<double>(
            key: ValueKey(_themeIdx),
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 800),
            builder: (ctx, fade, _) => AnimatedBuilder(
              animation: _bg,
              builder: (c2, ch) {
                final t = _bg.value;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(Colors.black,
                            Color.lerp(th.a, Colors.black, 0.85 + 0.1 * t)!, fade)!,
                        Color.lerp(Colors.black,
                            Color.lerp(th.b, Colors.black, 0.92 - 0.1 * t)!, fade)!,
                      ],
                    ),
                  ),
                  child: ch,
                );
              },
            ),
          ),
        ),
        SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _Enter(
                delay: 0,
                child: const Text('New video',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 14),
              _Enter(
                delay: 100,
                child: Row(
                  children: [
                    for (int i = 0; i < _uthemes.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: _Press(
                          onTap: () => setState(() => _themeIdx = i),
                          child: AnimatedScale(
                            scale: _themeIdx == i ? 1.2 : 1.0,
                            duration: const Duration(milliseconds: 250),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                    colors: [_uthemes[i].a, _uthemes[i].b]),
                                border: Border.all(
                                  color: _themeIdx == i
                                      ? Colors.white
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _Enter(
                delay: 200,
                child: _file == null ? _placeholder() : _preview(),
              ),
              const SizedBox(height: 16),
              _Enter(
                delay: 300,
                child: Row(
                  children: [
                    Expanded(
                      child: _Press(
                        onTap: _busy ? null : () => _pick(ImageSource.camera),
                        child: _actionBox(Icons.videocam, 'Camera', th),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Press(
                        onTap: _busy ? null : () => _pick(ImageSource.gallery),
                        child: _actionBox(Icons.video_library, 'Gallery', th),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Camera চাপলে ফোনের নিজস্ব ক্যামেরা খুলবে। ফ্ল্যাশ ও সামনে/পেছনের ক্যামেরা বদল সেখানেই পাবেন।',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 18),
              _Enter(
                delay: 400,
                child: Row(
                  children: [
                    const Text('Duration  '),
                    _chip('15s', _duration == 15, () => setState(() => _duration = 15)),
                    const SizedBox(width: 8),
                    _chip('60s', _duration == 60, () => setState(() => _duration = 60)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Enter(
                delay: 480,
                child: _field(_caption, 'Caption', 150, Icons.edit_note),
              ),
              const SizedBox(height: 10),
              _Enter(
                delay: 540,
                child: _field(_location, 'Location (optional)', 60, Icons.place),
              ),
              const SizedBox(height: 10),
              _Enter(
                delay: 600,
                child: _field(_sound, 'Sound name (optional)', 60, Icons.music_note),
              ),
              const SizedBox(height: 16),
              _Enter(
                delay: 660,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in _categories)
                      _chip(c[0], _category == c[1],
                          () => setState(() => _category = c[1])),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _Enter(
                delay: 720,
                child: AnimatedBuilder(
                  animation: _celebrate,
                  builder: (ctx, ch) => Transform.scale(
                    scale: 1 + 0.08 * math.sin(math.pi * _celebrate.value),
                    child: ch,
                  ),
                  child: _Press(
                    onTap: (_file == null || _busy) ? null : _post,
                    child: Opacity(
                      opacity: _file == null ? 0.5 : 1,
                      child: Container(
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [th.a, th.b]),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.5))
                            : const Text('Post',
                                style: TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text('সর্বোচ্চ ৫০ MB ও $_duration সেকেন্ড',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actionBox(IconData icon, String label, _UTheme th) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [th.a.withOpacity(0.25), th.b.withOpacity(0.25)]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Fades in and tilts up (3D-like) after a delay.
class _Enter extends StatefulWidget {
  final int delay;
  final Widget child;
  const _Enter({required this.delay, required this.child});

  @override
  State<_Enter> createState() => _EnterState();
}

class _EnterState extends State<_Enter> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 600));

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (ctx, ch) {
        final v = Curves.easeOutCubic.transform(_c.value);
        return Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.topCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateX((1 - v) * 0.6),
            child: ch,
          ),
        );
      },
    );
  }
}

/// Shrinks slightly while pressed, giving a tactile 3D-like press.
class _Press extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;
  const _Press({required this.onTap, required this.child});

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap?.call();
      },
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: widget.child,
      ),
    );
  }
}
