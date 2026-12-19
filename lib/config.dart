import 'package:supabase_flutter/supabase_flutter.dart';

// এই দুটো লাইনে আপনার Supabase-এর Project URL ও anon key বসান
const supabaseUrl = 'YOUR_PROJECT_URL';
const supabaseAnonKey = 'YOUR_ANON_KEY';

SupabaseClient get supabase => Supabase.instance.client;

const videoSelect = '*, profiles(username), likes(user_id), comments(id)';
