import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wavedrive/radio_api.dart';
import 'package:wavedrive/listening_store.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  const station=Station('one','Test Radio','https://example.com/stream','Sweden','',bitrate:128,codec:'MP3');
  setUp(()=>SharedPreferences.setMockInitialValues({}));
  test('station metadata survives serialization including older saved stations',(){
    final restored=Station.fromJson(station.toJson());
    expect(restored.bitrate,128);
    expect(restored.codec,'MP3');
    final old=Station.fromJson({'stationuuid':'old','name':'Old','url_resolved':'https://example.com/old'});
    expect(old.bitrate,0);
    expect(old.codec,'');
    expect(ListeningStore.estimatedMbPerHour(128),57.6);
    expect(ListeningStore.estimatedMbPerHour(0),isNull);
  });
  test('record only audible metadata, deduplicate repeated tracks and clear history',() async {
    final store=ListeningStore();
    store.observe(station,'Not playing',false);
    store.observe(station,'Artist - Song',true);
    store.observe(station,'Artist - Song',true);
    store.observe(station,'Another track',true);
    store.observe(station,null,false);
    final rows=await store.records(ListeningStore.songsKey);
    expect(rows.map((x)=>x['title']).toList(),['Another track','Artist - Song']);
    await store.clear(ListeningStore.songsKey);
    expect(await store.records(ListeningStore.songsKey),isEmpty);
  });
  test('count playing time, not paused time',() async {
    final store=ListeningStore();
    store.observe(station,null,true);
    await Future<void>.delayed(const Duration(milliseconds:1200));
    store.observe(station,null,false);
    final rows=await store.records(ListeningStore.statsKey);
    expect(rows,isNotEmpty);
    final total=rows.fold<int>(0,(n,r)=>n+(r['seconds'] as int));
    expect(total,greaterThanOrEqualTo(1));
    expect(rows.first['station'],'Test Radio');
    expect(await store.records(ListeningStore.statsKey),rows);
  });
}
