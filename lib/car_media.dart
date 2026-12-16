import 'radio_api.dart';

/// Media IDs include their browse origin, so a station appearing in multiple
/// folders always starts the queue belonging to the selected folder.
class CarStationId {
  final String group,id;
  const CarStationId(this.group,this.id);
  String encode()=> 'car:${Uri.encodeComponent(group)}:${Uri.encodeComponent(id)}';
  static CarStationId? parse(String value){
    if(!value.startsWith('car:'))return null;
    final parts=value.substring(4).split(':');
    if(parts.length!=2)return null;
    try{
      final group=Uri.decodeComponent(parts[0]),id=Uri.decodeComponent(parts[1]);
      if(group.isEmpty||id.isEmpty)return null;
      return CarStationId(group,id);
    }catch(_){return null;}
  }
}
const carPresetLimit=10;
List<String> normalizePresets(Iterable<String> ids,Iterable<Station> favorites){
  final valid=favorites.where((s)=>s.valid).map((s)=>s.id).toSet();
  return ids.where(valid.contains).toSet().take(carPresetLimit).toList();
}
List<Station> presetStations(Iterable<String> ids,Iterable<Station> favorites){
  final byId={for(final s in favorites)s.id:s};
  return normalizePresets(ids,favorites).map((id)=>byId[id]!).toList();
}
/// Preserve station names, and do not invent an artist when metadata lacks
/// an unambiguous separator.
(String?,String?) splitTrack(String? raw){
  final title=raw?.trim();
  if(title==null||title.isEmpty)return (null,null);
  for(final separator in [' - ',' – ',' — ']){
    final index=title.indexOf(separator);
    if(index>0&&index+separator.length<title.length){
      return (title.substring(0,index).trim(),title.substring(index+separator.length).trim());
    }
  }
  return (null,title);
}

/// Shared Dart catalogue contract. Native cold-start folders must mirror this
/// structure; the Android build validates their IDs before packaging.
const carRootFolders=<String>['car_presets','favorites','recent','discover'];
const carDiscoverFolders=<String>['popular','countries','genres'];
const carFolderLabels=<String,List<String>>{
 'car_presets':['Car presets','Bilfavoriter','Auto stanice'],
 'favorites':['Favorites','Favoriter','Omiljene'],
 'recent':['Recent','Senaste','Nedavno'],
 'discover':['Discover','Upptäck','Istraži'],
 'popular':['Popular stations','Populära stationer','Popularne stanice'],
 'countries':['Countries','Länder','Države'],
 'genres':['Genres','Genrer','Žanrovi'],
};
String carFolderLabel(String id,String language)=>carFolderLabels[id]![language=='sv'?1:language=='hr'?2:0];
