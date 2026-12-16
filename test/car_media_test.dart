import 'package:flutter_test/flutter_test.dart';
import 'package:wavedrive/car_media.dart';
import 'package:wavedrive/radio_api.dart';

void main(){
  test('Android Auto root has four unique browsable categories and preserves discovery',(){
    expect(carRootFolders,['car_presets','favorites','recent','discover']);
    expect(carDiscoverFolders,['popular','countries','genres']);
    expect({...carRootFolders,...carDiscoverFolders}.length,7);
    for(final id in [...carRootFolders,...carDiscoverFolders]){
      for(final lang in ['en','sv','hr']){expect(carFolderLabel(id,lang),isNotEmpty);}
    }
  });
  const station=Station('custom:1','Radio','https://example.com/live','','');
  test('station ID includes exact selected folder, even with special characters',(){
    for(final group in ['favorites','car_presets','favgroup:Rock / Švedska','country:SE']){
      final encoded=CarStationId(group,station.id).encode();
      final parsed=CarStationId.parse(encoded);
      expect(parsed?.group,group);
      expect(parsed?.id,station.id);
    }
    expect(CarStationId('favorites',station.id).encode(),isNot(CarStationId('car_presets',station.id).encode()));
    expect(CarStationId.parse('car:a:%'),isNull);
    expect(CarStationId.parse('custom:1'),isNull);
  });
  test('presets keep explicit order, remove duplicates and deleted favorites',(){
    const other=Station('2','Other','https://example.com/other','','');
    expect(normalizePresets(['2','missing','custom:1','2'],[station,other]),['2','custom:1']);
    expect(presetStations(['2','custom:1'],[station,other]).map((s)=>s.id),['2','custom:1']);
    expect(normalizePresets(['custom:1'],[other]),isEmpty);
  });
  test('presets are bounded to ten valid stations',(){
    final all=List.generate(15,(i)=>Station('$i','Radio $i','https://example.com/$i','',''));
    expect(normalizePresets(all.map((s)=>s.id),all).length,10);
  });
  test('metadata preserves raw title when artist is unavailable',(){
    expect(splitTrack(' Artist - Song '),('Artist','Song'));
    expect(splitTrack('Artist – Song'),('Artist','Song'));
    expect(splitTrack('Station announcement'),(null,'Station announcement'));
    expect(splitTrack(' '),(null,null));
  });
}
