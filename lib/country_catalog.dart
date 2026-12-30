import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'country_labels.dart';
import 'radio_api.dart';
import 'smart_stream.dart';

const homeCountryKey = 'catalog_home_iso';
const _cacheKey = 'catalog_countries_v1';
const _savedAt = 'catalog_countries_at';

String flagFor(String code) => code.isEmpty ? '🌍' :
    String.fromCharCodes(code.codeUnits.map((unit) => unit + 127397));

String countryLabel(String code, String language) =>
    countryLabels[code]?[language == 'sv' ? 1 : language == 'hr' ? 2 : 0] ?? code;

String foldLabel(String text) {
  const accented = 'áàâãäåćčçđéèêëíìîïñóòôõöšúùûüýž';
  const base =     'aaaaaacccdeeeeiiiinooooosuuuuyz';
  return text.toLowerCase().trim().split('').map((ch) {
    final index = accented.indexOf(ch);
    return index < 0 ? ch : base[index];
  }).join();
}

bool countryMatches(String code, String text, {bool exact=false}) {
  final term = foldLabel(text);
  return [code, ...?countryLabels[code]].any((s) =>
      exact ? foldLabel(s) == term : foldLabel(s).contains(term));
}

List<String> sortedCountries(Iterable<String> codes, String lang) {
  final labels = {for(final code in codes) code: foldLabel(countryLabel(code,lang))};
  return labels.keys.toList()..sort((a,b) => labels[a]!.compareTo(labels[b]!));
}

List<String> directoryCodes(List<dynamic> rows) {
  final result = <String>{};
  for(final row in rows.whereType<Map>()) {
    if((int.tryParse('${row['stationcount']}') ?? 0) <= 0) continue;
    final code = (row['iso_3166_1'] ?? row['countrycode'] ?? row['name'] ?? '')
        .toString().trim().toUpperCase();
    if(countryLabels.containsKey(code)) result.add(code);
  }
  return result.toList()..sort();
}

/// Keep the last complete list on network errors. Never hold up a car browse
/// request or the first-run picker waiting for a directory server.
class CountryCatalog {
  static Future<List<String>>? _pending;

  static List<String> cached(SharedPreferences prefs) {
    final codes = prefs.getStringList(_cacheKey)?.where(countryLabels.containsKey).toList();
    return codes == null || codes.isEmpty ? countryLabels.keys.toList() : codes;
  }

  static Future<List<String>> refresh(SharedPreferences prefs) {
    final age = DateTime.now().millisecondsSinceEpoch - (prefs.getInt(_savedAt) ?? 0);
    if(age >= 0 && age < const Duration(days:1).inMilliseconds && prefs.containsKey(_cacheKey)){
      return Future.value(cached(prefs));
    }
    return _pending ??= _fetch(prefs).whenComplete(() { _pending = null; });
  }

  static Future<List<String>> _fetch(SharedPreferences prefs) async {
    for(final host in RadioApi.hosts) {
      final client = http.Client();
      try {
        final response = await client.get(Uri.https(host,'/json/countries',{'hidebroken':'true'}),
          headers: RadioApi.headers).timeout(const Duration(seconds:6));
        if(response.statusCode != 200) continue;
        final codes = directoryCodes(jsonDecode(utf8.decode(response.bodyBytes)) as List);
        // Reject malformed or partial responses rather than shrinking the picker.
        if(codes.length < 100) continue;
        if(await prefs.setStringList(_cacheKey,codes)){
          await prefs.setInt(_savedAt,DateTime.now().millisecondsSinceEpoch);
        }
        return codes;
      } catch(_) {
        // Try the next mirror.
      } finally { client.close(); }
    }
    return cached(prefs);
  }
}

/// Filter presentation only. Keep the directory's full stream list for
/// Smart Stream, and never modify saved stations or listening history.
List<Station> uniqueStations(Iterable<Station> rows) {
  final urls = <String>{}, ids = <String>{}, names = <String>{};
  final result = <Station>[];
  for(final station in rows) {
    if(!station.valid) continue;
    final url = Uri.parse(station.url).removeFragment().toString();
    final country = station.country.toLowerCase().trim();
    final name = streamName(station.name);
    final identity = country.isEmpty || name.isEmpty || station.id.startsWith('custom:')
        ? null : '$country|$name';
    if(ids.contains(station.id) || urls.contains(url) ||
        (identity != null && names.contains(identity))) continue;
    ids.add(station.id);
    urls.add(url);
    if(identity != null) names.add(identity);
    result.add(station);
  }
  return result;
}

/// Keep every country reachable on hosts that truncate long lists.
Map<String,List<String>> countryGroups(Iterable<String> codes,String language) {
  final groups=<String,List<String>>{};
  for(final code in codes){
    final letter=foldLabel(countryLabel(code,language))[0].toUpperCase();
    final index='ABCDEFGHIJKLMNOPQRSTUVWXYZ'.indexOf(letter);
    final bucket=index<0?'#':String.fromCharCode(65+index);
    (groups[bucket]??=[]).add(code);
  }
  return groups;
}

const euCountries = {
  'AT','BE','BG','HR','CY','CZ','DK','EE','FI','FR','DE','GR','HU','IE',
  'IT','LV','LT','LU','MT','NL','PL','PT','RO','SK','SI','ES','SE'
};

// Only editorial Home suggestions are filtered. Explicit browsing, favorites,
// sharing and alternative stream resolution retain the complete directory.
final _religiousProgram = RegExp(
  r"(?:^|[^a-z0-9])(?:islam(?:ic|isch(?:e[rsnm]?)?|ique|ico|ica|sk[iaoe]?|isk[at]?)?|muslim(?:ska?|s|ani)?|qur['’ -]?an(?:ic)?|koran|kuran|mosque|masjid|adhan|azan|hadith|sunnah|nasheed|ramadan|ramazan|tilawah)(?:$|[^a-z0-9])|قرآن|القران|إسلام|اسلام|الاذان|إذَاعَة القرآن|ислам|коран",
  caseSensitive:false,
);

bool homeAllowed(Station station,{required bool euOnly}) {
  final code = station.countryCode.toUpperCase().trim();
  final country = station.country.trim().toLowerCase();
  if(code=='IR'||country=='ir'||country=='iran'||country=='ایران'||
      country.startsWith('iran,')||country.startsWith('iran (')||
      country.contains('islamic republic of iran'))return false;
  if(euOnly && !euCountries.contains(code) &&
      !euCountries.any((c)=>countryMatches(c,country,exact:true)))return false;
  return !_religiousProgram.hasMatch('${station.name} ${station.tags}');
}

List<Station> catalogResults(Iterable<Station> rows,{required bool home,required String code}){
  final filtered=home ? rows.where((s)=>homeAllowed(s,euOnly:code.isEmpty)) : rows;
  return uniqueStations(filtered);
}

/// EU is a regional feed, not the global vote chart. Read a few countries at
/// a time and interleave results so no single country fills the first screen.
const euOrder = [
  'SE','HR','DE','FR','IT','ES','AT','NL','PL','DK','FI','SI','BE','IE','PT',
  'RO','GR','CZ','SK','HU','BG','CY','EE','LV','LT','LU','MT'
];

Future<StationPage> euPage(RadioApi api,int offset,{SearchCancellation? cancellation}) async {
  final codes=euOrder.skip((offset~/RadioApi.pageSize)*3).take(3);
  final batches=await Future.wait(codes.map((code)async{
    try{
      final page=await api.page('',code,limit:24,cancellation:cancellation);
      return page.stations.where((s)=>homeAllowed(s,euOnly:true)).toList();
    }catch(_){return <Station>[];}
  }));
  if(batches.every((b)=>b.isEmpty))throw StateError('EU directory unavailable');
  final rows=<Station>[];
  for(var i=0;i<24;i++){
    for(final batch in batches){
      if(i<batch.length)rows.add(batch[i]);
    }
  }
  final hasMore=(offset~/RadioApi.pageSize+1)*3<euOrder.length;
  return StationPage(rows,hasMore?RadioApi.pageSize:rows.length);
}
