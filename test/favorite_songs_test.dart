import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wavedrive/favorite_songs.dart';
import 'package:wavedrive/listening_store.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(()=>SharedPreferences.setMockInitialValues({}));
  final date=DateTime.utc(2026,12,15);
  FavoriteSong song(String title,[String station='Radio One'])=>FavoriteSong(title,station,date,date);
  test('case and separator normalization prevents duplicate favorites across stations',(){
    final first=song('Artist - Song');
    final rows=FavoriteSongsStore.toggle([],first);
    expect(rows.single.title,first.title);
    expect(FavoriteSongsStore.toggle(rows,song('  ARTIST –  Song  ','Other Radio')),isEmpty);
    expect(FavoriteSong.keyOf('Artist - Song (Remix)'),isNot(first.key));
  });
  test('reject missing metadata and station name',(){
    expect(FavoriteSong.validTitle(null,'Radio'),isFalse);
    expect(FavoriteSong.validTitle(' radio ','Radio'),isFalse);
    expect(FavoriteSongsStore.toggle([],song('Radio One')),isEmpty);
  });
  test('persist and restore favorites independently of cleared song history',()async{
    final prefs=await SharedPreferences.getInstance();
    final rows=[song('Artist - Song'),song('Artist - Other')];
    await FavoriteSongsStore.save(prefs,rows);
    await prefs.setString(ListeningStore.songsKey,'[]');
    await ListeningStore().clear(ListeningStore.songsKey);
    final restored=FavoriteSongsStore.read(prefs);
    expect(restored.map((r)=>r.title),rows.map((r)=>r.title));
    expect(restored.first.discoveredAt,date);
    expect(restored.first.station,'Radio One');
  });
  test('invalid rows and duplicates are ignored on read',()async{
    final prefs=await SharedPreferences.getInstance();
    await prefs.setString(FavoriteSongsStore.storageKey,'not json');
    expect(FavoriteSongsStore.read(prefs),isEmpty);
    await FavoriteSongsStore.save(prefs,[song('Song'),song(' SONG ')]);
    expect(FavoriteSongsStore.read(prefs),hasLength(1));
  });
}
