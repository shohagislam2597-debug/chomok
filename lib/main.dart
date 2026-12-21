import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'feed.dart';
import 'upload.dart';
import 'profile.dart';
import 'inbox.dart';
import 'dart:async';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(const ChomokApp());
}

class ChomokApp extends StatelessWidget {
  const ChomokApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chomok',
      navigatorObservers: [routeObserver],
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: Colors.black,
        appBarTheme: const AppBarTheme(backgroundColor: Colors.black),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.pinkAccent,
          brightness: Brightness.dark,
        ),
      ),
      home: StreamBuilder<AuthState>(
        stream: supabase.auth.onAuthStateChange,
        builder: (context, _) {
          return supabase.auth.currentSession == null
              ? const AuthScreen()
              : const HomeShell();
        },
      ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _name = TextEditingController();
  bool _login = true;
  bool _busy = false;

  void _msg(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  bool _googleBusy = false;

  Future<void> _googleSignIn() async {
    setState(() => _googleBusy = true);
    try {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'io.supabase.chomok://login-callback/',
      );
    } catch (e) {
      _msg('Google sign-in শুরু করা যায়নি');
    }
    if (mounted) setState(() => _googleBusy = false);
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final pass = _pass.text;
    final name = _name.text.trim();
    if (email.isEmpty || pass.length < 6) {
      _msg('ইমেইল দিন এবং পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের দিন');
      return;
    }
    if (!_login && name.isEmpty) {
      _msg('একটা ইউজারনেম দিন');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_login) {
        await supabase.auth.signInWithPassword(email: email, password: pass);
      } else {
        await supabase.auth
            .signUp(email: email, password: pass, data: {'username': name});
      }
    } on AuthException catch (e) {
      _msg(e.message);
    } catch (_) {
      _msg('সাইন-আপ হয়নি। ইউজারনেমটি হয়তো আগেই নেওয়া হয়েছে');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Chomok',
                  style: TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.bold,
                      color: Colors.pinkAccent)),
              const SizedBox(height: 32),
              if (!_login) ...[
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                      labelText: 'ইউজারনেম', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'ইমেইল', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pass,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'পাসওয়ার্ড', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(_busy
                      ? 'অপেক্ষা করুন...'
                      : (_login ? 'লগইন' : 'সাইন আপ')),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _login = !_login),
                child: Text(_login
                    ? 'নতুন? অ্যাকাউন্ট খুলুন'
                    : 'আগে থেকেই অ্যাকাউন্ট আছে? লগইন'),
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Expanded(child: Divider()),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text('অথবা', style: TextStyle(color: Colors.grey)),
                  ),
                  Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _googleBusy ? null : _googleSignIn,
                  icon: const Icon(Icons.g_mobiledata, size: 28),
                  label: Text(_googleBusy
                      ? 'অপেক্ষা করুন...'
                      : 'Google দিয়ে লগইন করুন'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;
  int _unread = 0;
  Timer? _presenceTimer;

  @override
  void initState() {
    super.initState();
    _refreshUnread();
    _touchPresence();
    _presenceTimer =
        Timer.periodic(const Duration(seconds: 25), (_) => _touchPresence());
  }

  @override
  void dispose() {
    _presenceTimer?.cancel();
    super.dispose();
  }

  Future<void> _touchPresence() async {
    try {
      await supabase.from('profiles').update({
        'last_seen_at': DateTime.now().toUtc().toIso8601String()
      }).eq('id', supabase.auth.currentUser!.id);
    } catch (_) {}
  }

  Future<void> _refreshUnread() async {
    final n = await inboxUnread();
    if (mounted) setState(() => _unread = n);
  }

  void _go(int i) {
    setState(() => _i = i);
    if (i != 3) _refreshUnread();
  }

  Widget _page() {
    switch (_i) {
      case 0:
        return const FeedScreen(key: ValueKey('home'), friendsOnly: false);
      case 1:
        return const FeedScreen(key: ValueKey('friends'), friendsOnly: true);
      case 2:
        return UploadScreen(onDone: () => _go(0));
      case 3:
        return InboxScreen(onSeen: () {
          if (mounted) setState(() => _unread = 0);
        });
      default:
        return const ProfileScreen();
    }
  }

  Widget _navItem(int index, IconData icon, String label, {int badge = 0}) {
    final sel = _i == index;
    final color = sel ? Colors.white : Colors.white60;
    return Expanded(
      child: InkWell(
        onTap: () => _go(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, color: color, size: 26),
                  if (badge > 0)
                    Positioned(
                      right: -14,
                      top: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFE2C55),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          badge > 99 ? '99+' : '$badge',
                          style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _plus() {
    return Expanded(
      child: GestureDetector(
        onTap: () => _go(2),
        child: Center(
          child: Container(
            width: 46,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              gradient: const LinearGradient(
                  colors: [Color(0xFFFF4D8D), Color(0xFF7C4DFF)]),
            ),
            child: const Icon(Icons.add, color: Colors.white, size: 26),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _page(),
      bottomNavigationBar: Container(
        color: Colors.black,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 58,
            child: Row(
              children: [
                _navItem(0, _i == 0 ? Icons.home_filled : Icons.home_outlined,
                    'Home'),
                _navItem(1, Icons.group_outlined, 'Friends'),
                _plus(),
                _navItem(3, Icons.chat_bubble_outline, 'Inbox', badge: _unread),
                _navItem(4, Icons.person_outline, 'Profile'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
