import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'feed.dart';
import 'upload.dart';
import 'profile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(const ChomokApp());
}

class ChomokApp extends StatelessWidget {
  const ChomokApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chomok',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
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

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const FeedScreen(),
      UploadScreen(onDone: () => setState(() => _i = 0)),
      const ProfileScreen(),
    ];
    return Scaffold(
      body: pages[_i],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (v) => setState(() => _i = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'হোম'),
          NavigationDestination(
              icon: Icon(Icons.add_circle_outline), label: 'আপলোড'),
          NavigationDestination(
              icon: Icon(Icons.person_outline), label: 'প্রোফাইল'),
        ],
      ),
    );
  }
}
