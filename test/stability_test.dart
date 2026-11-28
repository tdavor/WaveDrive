import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:wavedrive/radio_api.dart';
import 'package:wavedrive/serial_commands.dart';
import 'package:wavedrive/update_service.dart';
import 'package:wavedrive/car_artwork.dart';
import 'package:wavedrive/listening_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  const station=Station('x','Radio','https://example.com/stream','Sweden','https://example.com/logo.png');
  test('salvage valid saved stations without losing all entries',(){
    final raw=jsonEncode([station.toJson(),null,{'stationuuid':123},station.toJson(),{'stationuuid':'broken','name':'Broken','url_resolved':'file:///etc/passwd'}]);
    expect(Station.decodeList(raw).map((s)=>s.id),['x']);
    expect(Station.decodeList('broken JSON'),isEmpty);
    expect(Station.decodeOne(jsonEncode(station.toJson()))?.name,'Radio');
    expect(Station.decodeOne('broken JSON'),isNull);
  });
  test('player mutations serialize and a failed command cannot block later commands',()async{
    final commands=SerialCommands(),gate=Completer<void>();
    final events=<String>[];
    final first=commands.run(()async{events.add('first');await gate.future;events.add('first done');});
    final failure=commands.run<void>(()async{events.add('failure');throw StateError('failed');});
    final checkedFailure=expectLater(failure,throwsStateError);
    final next=commands.run(()async{events.add('last');return 42;});
    await Future<void>.delayed(Duration.zero);
    expect(events,['first']);
    gate.complete();
    await first;await checkedFailure;
    expect(await next,42);
    expect(events,['first','first done','failure','last']);
  });
  test('stable updater ignores drafts, previews, invalid URLs, wrong ABI and incomplete assets',(){
    Map<String,dynamic> release(String tag,{bool draft=false,bool pre=false,String arch='arm64',String state='uploaded',String? url})=> {
      'tag_name':tag,'draft':draft,'prerelease':pre,'assets':[
        {'name':'WaveDrive-$tag-$arch.apk','state':state,'size':20000000,'digest':'sha256:'+'a'*64,'browser_download_url':url??'https://github.com/tdavor/WaveDrive/releases/download/$tag/WaveDrive-$tag-$arch.apk'}
      ]
    };
    final result=UpdateService.chooseStableRelease([
      release('v1.3.0',pre:true),release('v2.0.0',draft:true),release('v1.4.0-alpha.1'),
      release('v1.5.0',arch:'arm32'),release('v1.6.0',state:'new'),release('v1.7.0',url:'https://example.com/fake.apk'),
      release('v1.2.1'),release('v1.2.2'),
    ],'1.2.0','arm64');
    expect(result?.version,'v1.2.2');
    expect(result?.size,20000000);
    expect(result?.sha256?.length,64);
    expect(UpdateService.chooseStableRelease([release('v1.2.0')],'1.2.0','arm64'),isNull);
  });
  test('artwork cache keys change when the station artwork URL changes',(){
    const edited=Station('x','Radio','https://example.com/stream','Sweden','https://example.com/new.png');
    expect(CarArtwork.cacheKey(station),isNot(CarArtwork.cacheKey(edited)));
    expect(CarArtwork.cacheKey(station),matches(RegExp(r'^[A-Za-z0-9_-]+$')));
  });
  test('artwork maintenance removes oversized cache entries, not unrelated data',()async{
    final root=await Directory.systemTemp.createTemp('wave-cache-test');
    try{
      final dir=await Directory('${root.path}/car_artwork').create();
      final other=await File('${root.path}/favorites.json').writeAsString('keep');
      final old=await File('${dir.path}/old.png').open(mode:FileMode.write);
      await old.truncate(CarArtwork.maxBytes+1024);await old.close();
      await File('${dir.path}/old.png').setLastModified(DateTime(2020));
      await File('${dir.path}/new.png').writeAsBytes([1,2,3]);
      await File('${dir.path}/interrupted.tmp').writeAsString('temp');
      await CarArtwork(File('${root.path}/brand.webp').uri).maintain();
      expect(await File('${dir.path}/old.png').exists(),false);
      expect(await File('${dir.path}/new.png').exists(),true);
      expect(await File('${dir.path}/interrupted.tmp').exists(),false);
      expect(await other.readAsString(),'keep');
    }finally{await root.delete(recursive:true);}
  });
  test('malformed listening records do not hide valid entries',()async{
    SharedPreferences.setMockInitialValues({
      ListeningStore.songsKey:jsonEncode([null,{'title':'A','station':'Radio','at':'2026-11-28T10:00:00Z'},{'title':42}]),
    });
    final rows=await ListeningStore().records(ListeningStore.songsKey);
    expect(rows.single['title'],'A');
    expect(ListeningStore.checkpointInterval,const Duration(seconds:60));
  });
}
