import 'package:supabase_flutter/supabase_flutter.dart';

// এই দুটো লাইনে আপনার Supabase-এর Project URL ও anon key বসান
const supabaseUrl = 'https://syvjanatljtjpirfxmsz.supabase.co';
const supabaseAnonKey = 'sb_publishable_8SMXN4gO8a7Ci3GvWY9NUA_8ruAqHqr';

SupabaseClient get supabase => Supabase.instance.client;

const videoSelect = '*, profiles!user_id(username), likes(user_id), comments(id)';
