import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:supabase_flutter/supabase_flutter.dart';

const skillLabels = <String, String>{
  'pace': 'Hız', 'passing': 'Pas', 'shooting': 'Şut', 'finishing': 'Bitiricilik',
  'physical': 'Fizik', 'defending': 'Savunma', 'technique': 'Teknik',
};

class PlayerProfileRepository {
  final SupabaseClient client;
  final String? accountId;
  PlayerProfileRepository(this.client, {required this.accountId});
  String get _userId => accountId ?? (throw StateError('Giriş gerekli.'));

  Future<Map<String, dynamic>> biography(int playerId) async =>
    await client.from('player_bio_v311').select('birth_place,height_cm,weight_kg,preferred_foot').eq('player_id', playerId).maybeSingle() ?? {};

  Future<Map<String, dynamic>> skills(int playerId) async =>
    await client.from('player_skills_v311').select().eq('player_id', playerId).maybeSingle() ?? {};

  Future<void> saveBiography(int playerId, Map<String, dynamic> values) async {
    await client.from('player_bio_v311').upsert({'player_id': playerId, ...values}, onConflict: 'player_id');
  }
  Future<void> saveSkills(int playerId, Map<String, dynamic> values) async {
    await client.from('player_skills_v311').upsert({'player_id': playerId, ...values}, onConflict: 'player_id');
  }
  Future<Uint8List?> photo(int? playerId) async {
    final Map<String, dynamic>? row = playerId == null
      ? await client.from('account_avatar_v311').select('avatar_png').eq('user_id', _userId).maybeSingle()
      : await client.from('player_bio_v311').select('avatar_png').eq('player_id', playerId).maybeSingle();
    final raw = row?['avatar_png'];
    if (raw is! String || raw.isEmpty || raw.length > 400000) return null;
    return base64Decode(raw);
  }
  Future<void> savePhoto(int? playerId, Uint8List? png) async {
    final encoded = png == null ? null : base64Encode(png);
    if (encoded != null && encoded.length > 400000) throw StateError('Profil fotoğrafı çok büyük.');
    if (playerId == null) {
      await client.from('account_avatar_v311').upsert({'user_id': _userId, 'avatar_png': encoded}, onConflict:'user_id');
    } else {
      await client.from('player_bio_v311').upsert({'player_id': playerId, 'avatar_png': encoded}, onConflict:'player_id');
    }
  }
}

/// Decode and re-encode into a small, metadata-free PNG. Preserve aspect ratio.
Future<Uint8List> normalizeAvatar(Uint8List original) async {
  if (original.isEmpty || original.length > 5 * 1024 * 1024) throw ArgumentError('Fotoğraf en fazla 5 MB olabilir.');
  final buffer = await ui.ImmutableBuffer.fromUint8List(original);
  ui.Codec? codec;
  ui.Image? image;
  try {
    // The engine owns and disposes the buffer once handed to this API.
    codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (width, height) {
      if (width > 10000 || height > 10000 || width * height > 25000000 || width <= 0 || height <= 0) {
        throw ArgumentError('Fotoğraf çözünürlüğü çok yüksek.');
      }
      final largest = width > height ? width : height;
      final scale = largest > 192 ? 192 / largest : 1.0;
      return ui.TargetImageSize(width: (width * scale).round().clamp(1, 192).toInt(), height: (height * scale).round().clamp(1, 192).toInt());
    });
    image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null || data.lengthInBytes > 300000) throw StateError('Fotoğraf dönüştürülemedi.');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image?.dispose(); codec?.dispose();
  }
}
