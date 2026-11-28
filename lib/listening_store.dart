import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'radio_api.dart';

/// On-device listening records. Only ready, playing audio contributes time.
/// Writes are serialized; periodic checkpoints limit loss after process death.
class ListeningStore {
  static const songsKey='song_history_v1',statsKey='listening_stats_v1';
  Future<void> _tail=Future.value();
  Station? _station;
  String? _lastTitle;
  String? _lastId;
  int _accountedSeconds=0;
  static const checkpointInterval=Duration(seconds:60);
  void newStation(String id){_lastTitle=null;_lastId=null;}
  Stopwatch? _clock;
  Timer? _timer;
  void _enqueue(Future<void> Function(SharedPreferences) task){
    _tail=_tail.then((_) async {
      final p=await SharedPreferences.getInstance();
      await task(p);
    }).catchError((Object e){print('WaveDrive local listening record: $e');});
  }
  static String dayKey(DateTime t)=>'${t.year}-${t.month.toString().padLeft(2,'0')}-${t.day.toString().padLeft(2,'0')}';
  static List<Map<String,dynamic>> read(SharedPreferences p,String key){
    try{return (jsonDecode(p.getString(key)??'[]') as List).whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).where((r)=>key==songsKey?r['title'] is String&&r['station'] is String&&r['at'] is String:r['day'] is String&&r['station'] is String&&r['id'] is String&&r['seconds'] is num).toList();}
    catch(_){return [];}
  }
  void observe(Station? station,String? title,bool audible){
    final next=audible?station:null;
    if(_station?.id!=next?.id){
      _flush();
      _timer?.cancel();
      _timer=null;
      _station=next;
      _clock=next==null?null:(Stopwatch()..start());_accountedSeconds=0;
      if(next!=null)_timer=Timer.periodic(checkpointInterval,(_)=>_flush());
    }
    if(next==null||title==null||title.trim().isEmpty||title.trim()==next.name)return;
    final now=DateTime.now();
    final raw=title.trim();
    final track=raw.length>1024?raw.substring(0,1024):raw;
    if(_lastId==next.id&&_lastTitle==track)return;
    _lastId=next.id;_lastTitle=track;
    final record=<String,dynamic>{'station':next.name,'id':next.id,'title':track,'at':now.toUtc().toIso8601String()};
    _enqueue((p) async {
      final rows=read(p,songsKey);
      if(rows.isNotEmpty&&rows.first['id']==record['id']&&rows.first['title']==track){
        final old=DateTime.tryParse('${rows.first['at']}');
        if(old!=null&&now.difference(old)<const Duration(seconds:60))return;
      }
      await p.setString(songsKey,jsonEncode([record,...rows].take(500).toList()));
    });
  }
  void _flush(){
    final s=_station;
    final clock=_clock;
    if(s==null||clock==null)return;
    final elapsed=clock.elapsed.inSeconds;
    final seconds=elapsed-_accountedSeconds;
    if(seconds<=0)return;
    _accountedSeconds=elapsed;
    final now=DateTime.now();
    _enqueue((p) async {
      final cutoff=dayKey(DateTime(now.year,now.month,now.day-364));
      final rows=read(p,statsKey).where((r)=>r['day'] is String&&r['id'] is String&&r['seconds'] is num&&(r['day'] as String).compareTo(cutoff)>=0).toList();
      var remaining=seconds;
      var cursor=now.subtract(Duration(seconds:seconds));
      while(remaining>0){
        final nextDay=DateTime(cursor.year,cursor.month,cursor.day+1);
        final amount=remaining<nextDay.difference(cursor).inSeconds?remaining:nextDay.difference(cursor).inSeconds;
        if(amount<=0)break;
        final day=dayKey(cursor);
        final index=rows.indexWhere((r)=>r['day']==day&&r['id']==s.id);
        final total=amount+(index<0?0:(rows[index]['seconds'] as num? ?? 0).toInt());
        final entry=<String,dynamic>{'day':day,'id':s.id,'station':s.name,'seconds':total};
        if(index<0){rows.add(entry);}else{rows[index]=entry;}
        cursor=cursor.add(Duration(seconds:amount));remaining-=amount;
      }
      rows.sort((a,b)=>'${b['day']}'.compareTo('${a['day']}'));
      await p.setString(statsKey,jsonEncode(rows.take(20000).toList()));
    });
  }
  Future<void> checkpoint() async {_flush();await _tail;}
  Future<List<Map<String,dynamic>>> records(String key) async{
    await checkpoint();
    return read(await SharedPreferences.getInstance(),key);
  }
  Future<void> clear(String key) async {
    await checkpoint();
    _enqueue((p) async {await p.remove(key);});
    await _tail;
  }
  static double? estimatedMbPerHour(int kbps)=>kbps>0?kbps*3600/8000:null;
}
