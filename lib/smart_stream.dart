import 'radio_api.dart';

String _key(String value)=>value.trim().toLowerCase().replaceAll(RegExp(r'\s+'),' ');
String streamName(String value)=>_key(value).replaceFirst(
  RegExp(r'\s+[\[(]?\d{2,4}\s*(?:kbps|kbit/s|kb/s)[\])]?$',caseSensitive:false),'').trim();

/// Keep the original station identity. Only the player uses the resolved URL.
List<Station> streamChoices(Station original,Iterable<Station> rows,{required bool saveData}){
  final result=[original];
  final country=_key(original.country);
  final name=streamName(original.name);
  if(original.id.startsWith('custom:')||country.isEmpty||name.isEmpty)return result;
  final seen={original.url};
  for(final row in rows){
    if(!row.valid||_key(row.country)!=country||streamName(row.name)!=name||
        row.id.startsWith('custom:')||Uri.parse(row.url).userInfo.isNotEmpty)continue;
    if(seen.add(row.url))result.add(row);
    if(result.length==8)break;
  }
  if(saveData){
    int rate(Station s)=>s.bitrate>0?s.bitrate:1000000;
    final order=List<Station>.of(result);
    result.sort((a,b){
      final cmp=rate(a).compareTo(rate(b));
      return cmp==0?order.indexOf(a).compareTo(order.indexOf(b)):cmp;
    });
  }
  return result;
}

Station nextStream(List<Station> rows,String? failed){
  final index=rows.indexWhere((s)=>s.url==failed);
  return rows[(index+1)%rows.length];
}

String? stationLink(Station station){
  if(!station.valid)return null;
  final uri=Uri.parse(station.url);
  if(uri.userInfo.isNotEmpty||uri.toString().length>900)return null;
  return uri.toString();
}
