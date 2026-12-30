import 'package:flutter_test/flutter_test.dart';
import 'package:wavedrive/country_catalog.dart';
import 'package:wavedrive/country_labels.dart';
import 'package:wavedrive/radio_api.dart';
import 'package:wavedrive/smart_stream.dart';

Station station(String id,String name,{String code='HR',String tags='',String? url}) =>
    Station.fromJson({'stationuuid':id,'name':name,'url_resolved':url??'https://radio.example/$id',
      'country':countryLabel(code,'en'),'countrycode':code,'tags':tags});

class Directory extends RadioApi {
  @override
  Future<StationPage> page(String name,String country,{String tag='',int offset=0,int limit=100,
      SearchCancellation? cancellation}) async {
    return StationPage([station(country,'Radio $country',code:country),
      station('2$country','News $country',code:country)],2);
  }
}

void main(){
  test('all countries are translated, searchable and reachable in car folders',(){
    expect(countryLabels.length,greaterThanOrEqualTo(249));
    expect(flagFor('HR'),'🇭🇷');
    expect(flagFor('SE'),'🇸🇪');
    expect(countryMatches('SE','svedska'),isTrue);
    expect(countryMatches('AE','emirates'),isTrue);
    for(final lang in ['hr','en','sv']){
      final groups=countryGroups(sortedCountries(countryLabels.keys,lang),lang);
      expect(groups.values.expand((e)=>e),unorderedEquals(countryLabels.keys));
    }
  });
  test('directory ignores broken and unknown entries',(){
    expect(directoryCodes([
      {'iso_3166_1':'hr','stationcount':22},
      {'name':'HR','stationcount':'3'},
      {'countrycode':'VN','stationcount':'21'},
      {'iso_3166_1':'XX','stationcount':4},
      {'name':'SE','stationcount':0},
    ]),['HR','VN']);
  });
  test('remove repeats only in results, preserve Smart Stream and regional variations',(){
    final first=station('a','Split FM');
    final rows=[first,station('b',' Split  FM (128 kbps)'),station('c','Other',url:first.url+'#live'),
      station('d','Split FM',code:'DE'),station('e','Split FM 2')];
    expect(uniqueStations(rows).map((s)=>s.id),['a','d','e']);
    expect(streamChoices(first,rows,saveData:false).map((s)=>s.id),['a','b']);
  });
  test('home filter leaves explicit searches and unrelated stations untouched',(){
    final rows=[station('1','Music',code:'IR'),station('2','FM',tags:'music,islamic'),
      station('3','Radio Quran'),station('4','Islamabad FM',code:'PK'),station('5','P4',code:'SE'),
      station('6','Islamski radio'),station('7','إذاعة القرآن الكريم')];
    expect(catalogResults(rows,home:true,code:'SE').map((s)=>s.id),['4','5']);
    expect(catalogResults(rows,home:true,code:'').map((s)=>s.id),['5']);
    expect(catalogResults(rows,home:false,code:'IR'),rows);
  });
  test('EU pages interleave national results and cover the EU once',()async{
    final codes=<String>[];
    for(int offset=0;offset<1200;offset+=100){
      final page=await euPage(Directory(),offset);
      codes.addAll(page.stations.take(3).map((s)=>s.countryCode));
      if(page.count<100)break;
    }
    expect(codes.take(3),['SE','HR','DE']);
    expect(codes,unorderedEquals(euCountries));
  });
}
