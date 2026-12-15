import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class FavoriteSong {
  final String title,station;
  final DateTime discoveredAt,savedAt;
  const FavoriteSong(this.title,this.station,this.discoveredAt,this.savedAt);

  // Broadcasters supply free-form ICY metadata, not a universal track ID.
  // Normalize common separator variants, case and whitespace without
  // guessing artist/title or conflating different remixes.
  static String keyOf(String title)=>title.trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'\s+[-–—]\s+'), ' - ')
    .toLowerCase();
  String get key=>keyOf(title);
  static bool validTitle(String? title,String station){
    final raw=title?.trim()??'';
    return raw.isNotEmpty&&raw.length<=1024&&keyOf(raw)!=keyOf(station);
  }
  static FavoriteSong? fromJson(dynamic raw){
    if(raw is! Map)return null;
    final title=raw['title'],station=raw['station'],at=raw['at'],saved=raw['saved'];
    if(title is! String||station is! String||at is! String||saved is! String||!validTitle(title,station))return null;
    final discoveredAt=DateTime.tryParse(at),savedAt=DateTime.tryParse(saved);
    if(discoveredAt==null||savedAt==null)return null;
    return FavoriteSong(title.trim(),station,discoveredAt,savedAt);
  }
  Map<String,dynamic> toJson()=>{'title':title,'station':station,'at':discoveredAt.toUtc().toIso8601String(),'saved':savedAt.toUtc().toIso8601String()};
}

class FavoriteSongsStore {
  static const storageKey='favorite_songs_v1';
  static List<FavoriteSong> read(SharedPreferences prefs){
    try{
      final decoded=jsonDecode(prefs.getString(storageKey)??'[]');
      if(decoded is! List)return [];
      final seen=<String>{};
      return decoded.map(FavoriteSong.fromJson).whereType<FavoriteSong>().where((s)=>seen.add(s.key)).toList();
    }catch(_){return [];}
  }
  static List<FavoriteSong> toggle(List<FavoriteSong> rows,FavoriteSong song){
    if(!FavoriteSong.validTitle(song.title,song.station))return List.of(rows);
    if(rows.any((r)=>r.key==song.key))return rows.where((r)=>r.key!=song.key).toList();
    return [song,...rows];
  }
  static Future<void> save(SharedPreferences prefs,List<FavoriteSong> rows) async {
    if(!await prefs.setString(storageKey,jsonEncode(rows.map((s)=>s.toJson()).toList())))throw StateError('Favorite songs write failed');
  }
}
