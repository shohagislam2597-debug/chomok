import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'config.dart';
import 'blocked.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _private = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = supabase.auth.currentUser!.id;
      final p = await supabase
          .from('profiles')
          .select('is_private')
          .eq('id', me)
          .single();
      _private = (p['is_private'] as bool?) ?? false;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _togglePrivate(bool v) async {
    setState(() => _private = v);
    try {
      await supabase
          .from('profiles')
          .update({'is_private': v}).eq('id', supabase.auth.currentUser!.id);
    } catch (_) {
      if (mounted) setState(() => _private = !v);
    }
  }

  Future<void> _changePassword() async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Password বদলান'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration:
              const InputDecoration(hintText: 'নতুন পাসওয়ার্ড (৬+ অক্ষর)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Save')),
        ],
      ),
    );
    if (result == null || result.length < 6) return;
    try {
      await supabase.auth.updateUser(UserAttributes(password: result));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('পাসওয়ার্ড বদলেছে')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('পাসওয়ার্ড বদলানো যায়নি')));
      }
    }
  }

  Widget _section(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Text(title,
              style: const TextStyle(color: Colors.grey, fontSize: 13)),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF191919),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = supabase.auth.currentUser?.email ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Settings and privacy')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                _section('Account', [
                  ListTile(
                    leading: const Icon(Icons.email_outlined),
                    title: const Text('ইমেইল'),
                    subtitle: Text(email),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.lock_outline),
                    title: const Text('Password বদলান'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _changePassword,
                  ),
                ]),
                _section('Privacy', [
                  SwitchListTile(
                    secondary: const Icon(Icons.lock_person_outlined),
                    title: const Text('Private account'),
                    subtitle: const Text(
                        'চালু থাকলে শুধু ফলোয়াররা আপনার ভিডিও দেখবে'),
                    value: _private,
                    onChanged: _togglePrivate,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.block),
                    title: const Text('Blocked accounts'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const BlockedAccountsScreen()),
                    ),
                  ),
                ]),
                _section('Account', [
                  ListTile(
                    leading:
                        const Icon(Icons.logout, color: Colors.redAccent),
                    title: const Text('Log out',
                        style: TextStyle(color: Colors.redAccent)),
                    onTap: () {
                      supabase.auth.signOut();
                      Navigator.popUntil(context, (r) => r.isFirst);
                    },
                  ),
                ]),
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                      child: Text('Chomok v1.0',
                          style: TextStyle(color: Colors.grey))),
                ),
              ],
            ),
    );
  }
}
