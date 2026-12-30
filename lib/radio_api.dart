import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;

class Station {
  final String id, name, url, country, logo;
  final int bitrate;
  final String codec, countryCode, tags;
  const Station(this.id,this.name,this.url,this.country,this.logo,{this.bitrate=0,this.codec='',this.countryCode='',this.tags=''});
  factory Station.fromJson(Map<String,dynamic> j) => Station(
    _string(j['stationuuid']),_string(j['name']),_string(j['url_resolved']),
    _string(j['country']),_string(j['favicon']),
    bitrate:int.tryParse('${j['bitrate']??0}')??0,codec:_string(j['codec']),
    countryCode:_string(j['countrycode']),tags:_string(j['tags']));
  static String _string(dynamic v)=>v is String?v:'';
  bool get valid {
    final u=Uri.tryParse(url);
    return id.isNotEmpty&&name.trim().isNotEmpty&&u!=null&&
      (u.scheme=='http'||u.scheme=='https')&&u.host.isNotEmpty;
  }
  Map<String,dynamic> toJson()=>{'stationuuid':id,'name':name,'url_resolved':url,'country':country,'favicon':logo,'bitrate':bitrate,'codec':codec,
    if(countryCode.isNotEmpty)'countrycode':countryCode,if(tags.isNotEmpty)'tags':tags};
  /// Recover valid entries independently; never overwrite a damaged source on read.
  static List<Station> decodeList(String? raw){
    try{
      final decoded=jsonDecode(raw??'[]');
      if(decoded is! List)return [];
      final result=<Station>[],seen=<String>{};
      for(final entry in decoded){
        if(entry is! Map)continue;
        try{
          final station=Station.fromJson(Map<String,dynamic>.from(entry));
          if(station.valid&&seen.add(station.id))result.add(station);
        }catch(_){}
      }
      return result;
    }catch(_){return [];}
  }
  static Station? decodeOne(String? raw){
    try{
      if(raw==null)return null;
      final s=Station.fromJson(Map<String,dynamic>.from(jsonDecode(raw) as Map));
      return s.valid?s:null;
    }catch(_){return null;}
  }
}

/// Explicitly close the old request's client when a new phone search starts.
class SearchCancellation {
  final _clients=<http.Client>{};
  bool cancelled=false;
  void cancel(){cancelled=true;for(final client in _clients){client.close();}_clients.clear();}
}

class StationPage {
  final List<Station> stations;
  // The directory offset counts raw rows, including invalid or duplicate rows.
  final int count;
  const StationPage(this.stations,this.count);
}

class _CachedSearch {
  final List<Station> stations;
  final DateTime at;
  final int count;
  _CachedSearch(this.stations,this.count):at=DateTime.now();
}

class RadioApi {
  static const hosts=['de1.api.radio-browser.info','nl1.api.radio-browser.info'];
  static const headers={'User-Agent':'WaveDrive/1.5.0'};
  static const pageSize=100;
  static final _cache=<String,_CachedSearch>{};
  static const _cacheLimit=32;
  static const _ttl=Duration(minutes:5);
  static Map<String,String> searchParameters(String name,String country){
    final term=name.trim();
    final code=country.trim().toUpperCase();
    return {
      if(term.isNotEmpty) 'name':term,
      if(code.isNotEmpty) 'countrycode':code,
      'hidebroken':'true','order':'votes','reverse':'true','limit':'$pageSize',
    };
  }
  Future<List<Station>> search(String name,String country,{String tag='',SearchCancellation? cancellation}) async {
    return (await page(name,country,tag:tag,cancellation:cancellation)).stations;
  }
  Future<StationPage> page(String name,String country,{String tag='',int offset=0,int limit=pageSize,SearchCancellation? cancellation}) async {
    final parameters=searchParameters(name,country);
    parameters['limit']='$limit';
    if(offset>0)parameters['offset']='$offset';
    if(tag.trim().isNotEmpty)parameters['tag']=tag.trim();
    final key=jsonEncode(parameters);
    if(cancellation?.cancelled==true)throw StateError('Search cancelled');
    final cached=_cache.remove(key);
    if(cached!=null&&DateTime.now().difference(cached.at)<_ttl){
      _cache[key]=cached;
      return StationPage(List.of(cached.stations),cached.count);
    }
    for(final host in hosts){
      if(cancellation?.cancelled==true)throw StateError('Search cancelled');
      final client=http.Client();
      cancellation?._clients.add(client);
      try{
        final uri=Uri.https(host,'/json/stations/search',parameters);
        final response=await client.get(uri,headers:headers).timeout(const Duration(seconds:12));
        if(cancellation?.cancelled==true)throw StateError('Search cancelled');
        if(response.statusCode!=200)continue;
        final body=utf8.decode(response.bodyBytes);
        final json=jsonDecode(body);
        if(json is! List)continue;
        final stations=Station.decodeList(body);
        _cache[key]=_CachedSearch(List.of(stations),json.length);
        while(_cache.length>_cacheLimit){_cache.remove(_cache.keys.first);}
        return StationPage(stations,json.length);
      }catch(_){
        if(cancellation?.cancelled==true)throw StateError('Search cancelled');
      }finally{
        cancellation?._clients.remove(client);
        client.close();
      }
    }
    throw Exception('Radio directory unavailable');
  }
}
