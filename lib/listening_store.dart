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
  DateTime? _lastSongTime;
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
    try{return (jsonDecode(p.getString(key)??'[]') as List).map((e)=>Map<String,dynamic>.from(e as Map)).toList();}
    catch(_){return [];}
  }
  void observe(Station? station,String? title,bool audible){
    final next=audible?station:null;
    if(_station?.id!=next?.id){
      _flush();
      _timer?.cancel();
      _timer=null;
      _station=next;
      _clock=next==null?null:(Stopwatch()..start());
      if(next!=null)_timer=Timer.periodic(const Duration(seconds:15),(_)=>_flush());
    }
    if(next==null||title==null||title.trim().isEmpty||title.trim()==next.name)return;
    final now=DateTime.now();
    final track=title.trim();
    if(_lastId==next.id&&_lastTitle==track&&_lastSongTime!=null&&now.difference(_lastSongTime!)<const Duration(minutes:10))return;
    _lastId=next.id;_lastTitle=track;_lastSongTime=now;
    final record=<String,dynamic>{'station':next.name,'id':next.id,'title':track,'at':now.toIso8601String()};
    _enqueue((p) async {
      final rows=read(p,songsKey);
      if(rows.isNotEmpty&&rows.first['id']==record['id']&&rows.first['title']==track){
        final old=DateTime.tryParse('${rows.first['at']}');
        if(old!=null&&now.difference(old)<const Duration(minutes:10))return;
      }
      await p.setString(songsKey,jsonEncode([record,...rows].take(500).toList()));
    });
  }
  void _flush(){
    final s=_station;
    final clock=_clock;
    if(s==null||clock==null)return;
    final seconds=clock.elapsed.inSeconds;
    if(seconds<=0)return;
    clock.reset();
    final now=DateTime.now();
    _enqueue((p) async {
      final cutoff=dayKey(now.subtract(const Duration(days:365)));
      final rows=read(p,statsKey).where((r)=>'${r['day']}'.compareTo(cutoff)>=0).toList();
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
    if(key==songsKey){_lastTitle=null;_lastId=null;_lastSongTime=null;}
  }
  static double? estimatedMbPerHour(int kbps)=>kbps>0?kbps*3600/8000:null;
}
