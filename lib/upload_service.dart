import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const int maxUploadBytes = 50 * 1024 * 1024;

List<String> extractTags(String s) {
  return RegExp(r'#([\p{L}\p{N}_]+)', unicode: true)
      .allMatches(s)
      .map((m) => m.group(1)!.toLowerCase())
      .toSet()
      .toList();
}

class UploadRequest {
  final XFile file;
  final String caption;
  final String location;
  final String sound;
  final String category;
  const UploadRequest({
    required this.file,
    required this.caption,
    required this.location,
    required this.sound,
    required this.category,
  });
}

class UploadTooBigException implements Exception {
  @override
  String toString() => 'UploadTooBigException';
}

/// Uploads the video file to storage and saves its row in the videos table.
/// Throws [UploadTooBigException] if the file is larger than 50 MB.
Future<void> uploadVideo(UploadRequest r) async {
  final size = await r.file.length();
  if (size > maxUploadBytes) throw UploadTooBigException();

  final uid = supabase.auth.currentUser!.id;
  final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.mp4';
  await supabase.storage.from('videos').upload(
        path,
        File(r.file.path),
        fileOptions: const FileOptions(contentType: 'video/mp4'),
      );
  final url = supabase.storage.from('videos').getPublicUrl(path);
  await supabase.from('videos').insert({
    'user_id': uid,
    'video_url': url,
    'caption': r.caption,
    'category': r.category,
    'location': r.location.isEmpty ? null : r.location,
    'sound_name': r.sound.isEmpty ? null : r.sound,
    'hashtags': extractTags(r.caption),
  });
}
