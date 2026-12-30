import 'dart:async';
import 'dart:convert';
import 'package:rxdart/rxdart.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'radio_api.dart';
import 'country_catalog.dart';
import 'country_labels.dart';
import 'automation_policy.dart';
import 'smart_stream.dart';
import 'listening_store.dart';
import 'car_artwork.dart';
import 'serial_commands.dart';
import 'live_resume_policy.dart';
import 'car_media.dart';
import 'playback_audio.dart';

class RadioHandler extends BaseAudioHandler {
  final _children=<String,BehaviorSubject<Map<String,dynamic>>>{};
  BehaviorSubject<Map<String,dynamic>> _subject(String id)=>_children.putIfAbsent(id,()=>BehaviorSubject.seeded(<String,dynamic>{}));
  @override ValueStream<Map<String,dynamic>> subscribeToChildren(String parentMediaId)=>_subject(parentMediaId);
  void refreshChildren(String id)=>_children[id]?.add(<String,dynamic>{});
  Future<void> updateStoredCustomStation(Station station,{bool removed=false})async{
    invalidateStation(station,removed:removed);
    await _recentWrites.run(()async{
      final p=await SharedPreferences.getInstance();
      final list=await stored('recent');
      final next=removed?list.where((s)=>s.id!=station.id):list.map((s)=>s.id==station.id?station:s);
      await p.setString('recent',jsonEncode(next.map((s)=>s.toJson()).toList()));
      refreshChildren('recent');historyChanged.add(historyChanged.value+1);
    });
  }
  void invalidateStation(Station station,{bool removed=false}){
    _browseStations.remove(station.id);
    for(final key in _browseLists.keys.toList()){
      final list=_browseLists[key]!;
      if(!list.any((s)=>s.id==station.id))continue;
      _browseLists[key]=removed?list.where((s)=>s.id!=station.id).toList():list.map((s)=>s.id==station.id?station:s).toList();
      refreshChildren(key);
    }
    _replaceActive(removed?_active.where((s)=>s.id!=station.id).toList():_active.map((s)=>s.id==station.id?station:s).toList());
    if(!removed){_browseStations[station.id]=station;if(current?.id==station.id&&current?.url==station.url){current=station;mediaItem.add(_playingItem(station));unawaited(_preparePlayingArtwork(station,_generation));}}
    refreshChildren('favorites');refreshChildren('recent');
  }
  final equalizer=AndroidEqualizer();
  late final player=AudioPlayer(handleInterruptions:false,handleAudioSessionActivation:false,androidApplyAudioAttributes:false,audioPipeline:AudioPipeline(androidAudioEffects:[equalizer]),audioLoadConfiguration:const AudioLoadConfiguration(androidLoadControl:AndroidLoadControl(minBufferDuration:Duration(seconds:30),maxBufferDuration:Duration(seconds:60),bufferForPlaybackDuration:Duration(seconds:2),bufferForPlaybackAfterRebufferDuration:Duration(seconds:4))));
  final api=RadioApi();
  final listening=ListeningStore();
  void _recordListening()=>listening.observe(current,nowPlaying.value,_wanted&&!_opening&&!_recovering&&_failure==null&&player.playing&&player.processingState==ProcessingState.ready);
  List<Station> _active=[];
  final Map<String,Station> _browseStations={};
  final Map<String,List<Station>> _browseLists={};
  final _browseFetched=<String,DateTime>{};
  final _commands=SerialCommands();
  final _recentWrites=SerialCommands();
  final _favoriteWrites=SerialCommands();
  final favoritesChanged=BehaviorSubject<List<Station>?>.seeded(null);
  List<Station> _favoriteCache=[];
  List<String> _presetIds=[];
  String _language='en';
  String? _activeGroup;
  bool _isFavorite=false;
  bool _offline=false,_hasPlayed=false;
  Timer? _offlineProbe;
  Timer? _networkDebounce;
  String? _networkSignature;
  String _tr(String en,String sv,String hr)=>_language=='sv'?sv:_language=='hr'?hr:en;
  Future<void> initializeCar()=>_favoriteWrites.run(()async{
    try{
      final p=await SharedPreferences.getInstance();await p.reload();
      _language=p.getString('language')??'en';
      _favoriteCache=await stored('favorites');
      _presetIds=normalizePresets(p.getStringList('car_presets')??[],_favoriteCache);
      favoritesChanged.add(List.of(_favoriteCache));
      _isFavorite=_favoriteCache.any((s)=>s.id==current?.id);
      _broadcast();
    }catch(_){}
  });
  void homeChanged(){
    _browseFetched.remove('popular');
    _browseLists.remove('popular');
    refreshChildren('countries');
    refreshChildren('popular');
  }
  Future<void> setCarLanguage(String language)async{
    _language=language;
    _broadcast();
    refreshChildren(AudioService.browsableRootId);
    refreshChildren('discover');
    refreshChildren('countries');
  }
  Future<List<String>> carPresetIds()=>_favoriteWrites.run(()async{
    final p=await SharedPreferences.getInstance();await p.reload();
    return normalizePresets(p.getStringList('car_presets')??[],await stored('favorites'));
  });
  Future<void> saveCarPresets(List<String> ids)=>_favoriteWrites.run(()async{
    final p=await SharedPreferences.getInstance();
    final favorites=await stored('favorites');
    final normalized=normalizePresets(ids,favorites);
    if(!await p.setStringList('car_presets',normalized))throw StateError('Preset save failed');
    _presetIds=normalized;
    _browseLists.remove('car_presets');
    refreshChildren('car_presets');
    if(_activeGroup=='car_presets')_replaceActive(presetStations(_presetIds,favorites));
    _broadcast();
  });
  Future<void> setFavorite(Station s,bool value,{bool onlyIfPresent=false})=>_favoriteWrites.run(()async{
    if(value&&!s.valid)return;
    final p=await SharedPreferences.getInstance();
    final favorites=await stored('favorites');
    final index=favorites.indexWhere((x)=>x.id==s.id);
    if(value){
      if(index<0){if(onlyIfPresent)return;favorites.add(s);}else{favorites[index]=s;}
    }else if(index>=0){favorites.removeAt(index);}
    if(!await p.setString('favorites',jsonEncode(favorites.map((s)=>s.toJson()).toList())))throw StateError('Favorite save failed');
    _favoriteCache=favorites;
    _presetIds=normalizePresets(p.getStringList('car_presets')??[],favorites);
    await p.setStringList('car_presets',_presetIds);
    favoritesChanged.add(List.of(favorites));
    _isFavorite=favorites.any((x)=>x.id==current?.id);
    for(final key in _browseLists.keys.where((key)=>key=='favorites'||key=='car_presets'||key.startsWith('favgroup:')).toList()){
      _browseLists.remove(key);refreshChildren(key);
    }
    refreshChildren('favorites');refreshChildren('car_presets');
    if(_activeGroup=='favorites')_replaceActive(favorites);
    if(_activeGroup=='car_presets')_replaceActive(presetStations(_presetIds,favorites));
    if(_activeGroup?.startsWith('favgroup:')==true){
      final byId={for(final f in favorites)f.id:f};
      _replaceActive([for(final s in _active)if(byId.containsKey(s.id))byId[s.id]!]);
    }
    _broadcast();
  });
  @override Future<dynamic> customAction(String name,[Map<String,dynamic>? extras])async{
    if(name=='wavedrive_favorite_add'||name=='wavedrive_favorite_remove'){
      final station=current;
      if(station!=null&&extras?['stationId']==station.id){
        try{await setFavorite(station,name=='wavedrive_favorite_add');}catch(e){print('WaveDrive favorite save failed: $e');}
      }
      return null;
    }
    return super.customAction(name,extras);
  }
  void _replaceActive(List<Station> list){
    final seen=<String>{};
    _active=[for(final s in list)if(s.valid&&seen.add(s.id))s].take(100).toList();
    queue.add(_active.map(_queueItem).toList());
  }
  void _waitForNetwork(int generation){
    if(!_valid(generation)||!_offline||_offlineProbe!=null)return;
    _offlineProbe=Timer(const Duration(seconds:30),()async{
      _offlineProbe=null;
      if(!_valid(generation)||!_offline)return;
      try{_networkChanged(await Connectivity().checkConnectivity());}catch(_){}
      if(_valid(generation)&&_offline)_waitForNetwork(generation);
    });
  }
  void _networkChanged(List<ConnectivityResult> results){
    final signature=(results.map((r)=>r.name).toList()..sort()).join(',');
    if(signature==_networkSignature)return;
    final wasOffline=_offline;
    _networkSignature=signature;
    _mobile=results.contains(ConnectivityResult.mobile)&&!results.contains(ConnectivityResult.wifi)&&!results.contains(ConnectivityResult.ethernet);
    _offline=results.isEmpty||results.every((r)=>r==ConnectivityResult.none);
    _networkDebounce?.cancel();
    _offlineProbe?.cancel();_offlineProbe=null;
    if(!_wanted||_liveResume.interrupted)return;
    if(_offline){
      final generation=_newGeneration();
      _cancelTimers();_opening=false;_recovering=true;_failure=null;
      _broadcast();
      _waitForNetwork(generation);
      unawaited(_commands.run(()async{
        if(_valid(generation)&&_offline)await _closeStream();
      }).catchError((Object _){}));
      return;
    }
    // A network type is not proof of internet access. Only accelerate a
    // pending reconnect; never interrupt healthy audio for a transport event.
    if(wasOffline||_recovering||_opening||player.processingState!=ProcessingState.ready){
      _networkDebounce=Timer(const Duration(seconds:1),(){
        final s=current;
        if(!_wanted||_offline||_liveResume.interrupted||s==null)return;
        if(!wasOffline&&!_recovering&&!_opening&&player.processingState==ProcessingState.ready)return;
        final generation=_newGeneration();
        _cancelTimers();_attempt=0;_failure=null;_recovering=true;_opening=true;_broadcast();
        unawaited(_connect(s,generation));
      });
    }
  }
  int _intentSerial=0;
  Completer<void>? _loadCancellation;
  final AudioSession session;
  final _liveResume=LiveResumePolicy();
  bool _focusHeld=false,_keepPausedSession=false;
  bool _alarmPlayback=false;
  bool? _configuredAlarm;
  double? _volumeBeforeDuck;
  int _newGeneration(){
    final pending=_loadCancellation;
    if(pending!=null&&!pending.isCompleted)pending.complete();
    return ++_generation;
  }
  List<MediaItem> _remember(String group,List<Station> list){
    final limited=list.take(100).toList();
    _browseLists.remove(group);_browseLists[group]=limited;
    while(_browseLists.length>36){final key=_browseLists.keys.first;_browseLists.remove(key);_browseFetched.remove(key);}
    _browseStations.clear();
    for(final entries in _browseLists.values){for(final s in entries){_browseStations[s.id]=s;}}
    unawaited(_prepareBrowseArtwork(group,limited));
    return limited.map((s)=>_browseItem(s,group)).toList();
  }
  Future<void> _prepareBrowseArtwork(String group,List<Station> stations) async {
    final results=await Future.wait(stations.map(artwork.prepare));
    if(results.any((changed)=>changed)){
      refreshChildren(group);
      if(_activeGroup==group)queue.add(_active.map(_queueItem).toList());
    }
  }
  Station? current;
  int _generation=0;
  bool _wanted=false, _opening=false, _recovering=false;
  bool _mobile=false;
  bool smartStream=true, saveMobile=false;
  Station? resolvedStream;
  String? _lastStreamUrl;
  int _streamFailures=0;
  Future<Station> _resolveStream(Station station,int generation)async{
    if(station.id.startsWith('custom:')||station.country.trim().isEmpty)return station;
    final prefs=await SharedPreferences.getInstance();
    smartStream=prefs.getBool('smart_stream')??true;
    saveMobile=prefs.getBool('save_mobile')??false;
    final saver=saveMobile&&_mobile;
    if(!smartStream||(!saver&&_streamFailures==0))return station;
    final request=SearchCancellation();
    try{
      final rows=await api.search(streamName(station.name),'',cancellation:request)
          .timeout(Duration(seconds:_streamFailures==0?2:4));
      if(!_valid(generation))return station;
      final choices=streamChoices(station,rows,saveData:saver);
      return nextStream(choices,_streamFailures>0?_lastStreamUrl:null);
    }finally{request.cancel();}
  }
  int _attempt=0;
  String? _failure;
  Timer? _retry, _stall, _stable;
  static const _maxRetries=6;
  bool _valid(int generation)=>generation==_generation&&_wanted;
  void _cancelTimers(){_offlineProbe?.cancel();_offlineProbe=null;_networkDebounce?.cancel();_networkDebounce=null;_retry?.cancel();_retry=null;_stall?.cancel();_stall=null;_stable?.cancel();_stable=null;}
  void _scheduleRetry(int generation,String reason){
    if(!_valid(generation)||_opening||_retry!=null)return;
    if(_offline){_recovering=true;_broadcast();_waitForNetwork(generation);return;}
    _stall?.cancel();_stall=null;_stable?.cancel();_stable=null;
    _streamFailures++;
    if(_attempt>=_maxRetries&&!_hasPlayed){
      _wanted=false;_alarmPlayback=false;_recovering=false;_failure='Stream unavailable: '+reason;
      listening.observe(null,null,false);
      unawaited(_commands.run(()async{if(generation!=_generation)return;try{await _closeStream();}finally{await _releaseFocus();if(generation==_generation)await _restoreMediaAudio();}}).catchError((Object _){}));
      playbackState.add(playbackState.value.copyWith(processingState:AudioProcessingState.error,errorMessage:'Stream unavailable: '+reason,playing:false));
      return;
    }
    final delay=_attempt>=_maxRetries?60:[1,2,4,8,15,30][_attempt++];
    _recovering=true;
    print('WaveDrive: reconnect $_attempt/$_maxRetries in ${delay}s: $reason');
    _broadcast();
    _retry=Timer(Duration(seconds:delay),(){
      _retry=null;
      final s=current;
      if(_valid(generation)&&s!=null)unawaited(_connect(s,generation));
    });
  }
  void _observe(PlayerState state){
    _broadcast();
    if(!_wanted||_opening||_recovering)return;
    if(!state.playing){_stall?.cancel();_stall=null;_stable?.cancel();_stable=null;return;}
    final generation=_generation;
    if(state.processingState==ProcessingState.completed){
      _scheduleRetry(generation,'Stream ended');
      return;
    }
    if(state.playing&&(state.processingState==ProcessingState.buffering||state.processingState==ProcessingState.loading||state.processingState==ProcessingState.idle)){
      _stable?.cancel();_stable=null;
      _stall??=Timer(const Duration(seconds:15),(){_stall=null;_scheduleRetry(generation,'Buffering timeout');});
    }else{
      _stall?.cancel();_stall=null;
    }
    if(state.playing&&state.processingState==ProcessingState.ready){
      _hasPlayed=true;
      _stable??=Timer(const Duration(seconds:60),(){_stable=null;if(_valid(generation)){_attempt=0;_streamFailures=0;}});
    }else{_stable?.cancel();_stable=null;}
  }
  StreamSubscription<IcyMetadata?>? _icySub;
  final nowPlaying=BehaviorSubject<String?>.seeded(null);
  final sleepDeadline=BehaviorSubject<DateTime?>.seeded(null);
  Timer? _sleepTimer;
  void setSleepTimer(Duration? duration){
    _sleepTimer?.cancel();_sleepTimer=null;
    if(duration==null||duration<=Duration.zero){sleepDeadline.add(null);return;}
    sleepDeadline.add(DateTime.now().add(duration));
    _sleepTimer=Timer(duration,(){
      setSleepTimer(null);
      unawaited(stop());
    });
  }
  final historyChanged=BehaviorSubject<int>.seeded(0);
  final Uri? fallbackArt;
  late final CarArtwork artwork=CarArtwork(fallbackArt);
  RadioHandler({required this.session,this.fallbackArt}){
    session.interruptionEventStream.listen(_onInterruption);
    final connectivity=Connectivity();
    connectivity.onConnectivityChanged.listen(_networkChanged,onError:(Object _){});
    unawaited(connectivity.checkConnectivity().then((results){if(_networkSignature==null)_networkChanged(results);}).catchError((Object _){}));
    session.becomingNoisyEventStream.listen((_){unawaited(pause());});
    unawaited(artwork.maintain().catchError((Object _){ }));
    player.playbackEventStream.listen((_)=>_broadcast(),onError:(Object e,StackTrace st){
      if(!_opening)_scheduleRetry(_generation,e.toString());
    });
    player.playerStateStream.listen(_observe);
  }
  // Keep the focus request registered across transient loss so Android can
  // notify us of the gain event. Release it for explicit pause/stop or loss.
  Future<void> _releaseFocus() async {
    _focusHeld=false;
    try{await session.setActive(false);}catch(_){}
  }
  // This runs only inside the serialized playback command queue, after the
  // old stream stops. Focus and actual player attributes must agree.
  Future<void> _configurePlaybackAudio(bool alarm) async {
    if(_configuredAlarm==alarm)return;
    _configuredAlarm=null;
    if(_focusHeld)await _releaseFocus();
    final config=radioAudioConfiguration(alarm:alarm);
    await session.configure(config);
    await player.setAndroidAudioAttributes(config.androidAudioAttributes!);
    _configuredAlarm=alarm;
  }
  Future<void> _restoreMediaAudio() async {
    try{await _configurePlaybackAudio(false);}catch(e){print('WaveDrive: media audio configuration failed');}
  }
  Future<void> _closeStream() async {
    await _icySub?.cancel();_icySub=null;
    try{await player.stop();}finally{
      if(nowPlaying.value!=null){
        nowPlaying.add(null);
        if(current!=null)mediaItem.add(_playingItem(current!));
      }
    }
  }
  void _setDucked(bool duck){
    if(duck){
      if(!_wanted||_volumeBeforeDuck!=null)return;
      _volumeBeforeDuck=player.volume;
      unawaited(player.setVolume(player.volume*0.25).catchError((Object _){}));
    }else{
      final previous=_volumeBeforeDuck;
      _volumeBeforeDuck=null;
      if(previous!=null)unawaited(player.setVolume(previous).catchError((Object _){}));
    }
  }
  void _onInterruption(AudioInterruptionEvent event){
    if(event.type==AudioInterruptionType.duck){
      // Android may duck automatically without delivering an event. If an
      // event is delivered, reduce the player volume instead of reconnecting.
      _setDucked(event.begin);
      return;
    }
    if(event.begin){
      _setDucked(false);
      if(event.type==AudioInterruptionType.pause){
        if(_liveResume.beginTransient(playbackRequested:_wanted)){
          unawaited(_pauseLive(retainFocus:true));
        }
      }else{
        // Permanent/unknown loss must never cause an unsolicited restart.
        _liveResume.cancel();
        if(_wanted||_focusHeld||_keepPausedSession)unawaited(_pauseLive(retainFocus:false));
      }
    }else if(event.type==AudioInterruptionType.pause){
      if(_liveResume.endTransient())unawaited(play());
    }
  }
  void _broadcast(){
    _recordListening();
    final active=_failure==null&&_wanted&&(_opening||_recovering||player.playing);
    final processing=_failure!=null?AudioProcessingState.error:(!_wanted&&_keepPausedSession)?AudioProcessingState.ready:(_wanted&&(_opening||_recovering||player.processingState==ProcessingState.idle))?AudioProcessingState.buffering:const {ProcessingState.idle:AudioProcessingState.idle,ProcessingState.loading:AudioProcessingState.loading,ProcessingState.buffering:AudioProcessingState.buffering,ProcessingState.ready:AudioProcessingState.ready,ProcessingState.completed:AudioProcessingState.completed}[player.processingState]!;
    playbackState.add(PlaybackState(
      controls:[MediaControl.skipToPrevious,active?MediaControl.pause:MediaControl.play,MediaControl.skipToNext,if(current!=null)MediaControl.custom(androidIcon:_isFavorite?'drawable/ic_car_favorite':'drawable/ic_car_favorite_border',label:_isFavorite?_tr('Remove favorite','Ta bort favorit','Ukloni favorit'):_tr('Add favorite','Lägg till favorit','Dodaj favorit'),name:_isFavorite?'wavedrive_favorite_remove':'wavedrive_favorite_add',extras:{'stationId':current!.id}),MediaControl.stop],
      androidCompactActionIndices:const [0,1,2],
      systemActions:const {MediaAction.playFromMediaId,MediaAction.playPause,MediaAction.skipToQueueItem},
      queueIndex:_active.any((s)=>s.id==current?.id)?_active.indexWhere((s)=>s.id==current?.id):null,
      errorMessage:_failure,
      processingState:processing,
      playing:active,updatePosition:_wanted?player.position:Duration.zero,bufferedPosition:_wanted?player.bufferedPosition:Duration.zero,speed:player.speed));
  }
  MediaItem item(Station s)=>MediaItem(id:s.id,title:s.name,isLive:true,album:s.country,displayTitle:s.name,displaySubtitle:s.country,artUri:artwork.uri(s),extras:{'url':s.url,'country':s.country,'logo':s.logo,'stationName':s.name,'bitrate':s.bitrate,'codec':s.codec});
  MediaItem _browseItem(Station s,String group)=>item(s).copyWith(id:CarStationId(group,s.id).encode());
  // The host associates the expanded player with the browsed media ID.
  // Keep the session metadata and queue IDs consistent with the chosen folder.
  MediaItem _queueItem(Station s)=>_activeGroup==null?item(s):_browseItem(s,_activeGroup!);
  MediaItem _playingItem(Station s){
    final base=_queueItem(s);
    final song=nowPlaying.value;
    final (artist,title)=splitTrack(song);
    final path=artwork.localPath(s);
    return base.copyWith(title:title??s.name,artist:artist,album:s.name,displayTitle:title??s.name,displaySubtitle:artist==null?s.name:'$artist • ${s.name}',extras:{...base.extras!,if(song!=null)'trackText':song,if(path!=null)'artCacheFile':path});
  }
  Future<void> _preparePlayingArtwork(Station s,int generation) async {
    if(await artwork.prepare(s,priority:true)&&_valid(generation)&&current?.id==s.id){
      mediaItem.add(_playingItem(current!));
      queue.add(_active.map(_queueItem).toList());
    }
  }
  static const _genres=<String,List<String>>{
    'news':['News','Nyheter','Vijesti'],'pop':['Pop','Pop','Pop'],'rock':['Rock','Rock','Rock'],'dance':['Dance','Dans','Dance'],'jazz':['Jazz','Jazz','Jazz'],'classical':['Classical','Klassiskt','Klasična'],'80s':['80s','80-tal','80-e'],'90s':['90s','90-tal','90-e'],'local':['Local','Lokalt','Lokalno'],
  };
  MediaItem _folder(String id,String title)=>MediaItem(id:id,title:title,artUri:artwork.logo,playable:false);
  Station station(MediaItem m)=>Station(CarStationId.parse(m.id)?.id??m.id,m.extras?['stationName'] as String? ?? m.title,m.extras?['url'] as String? ?? '',m.extras?['country'] as String? ?? '',m.extras?['logo'] as String? ?? '',bitrate:(m.extras?['bitrate'] as num?)?.toInt()??0,codec:m.extras?['codec'] as String? ?? '');
  Future<List<Station>> stored(String key) async {
    final p=await SharedPreferences.getInstance();await p.reload();
    final raw=p.get(key);return Station.decodeList(raw is String?raw:null);
  }
  @override Future<List<MediaItem>> getChildren(String parentMediaId,[Map<String,dynamic>? options]) async {
    if(parentMediaId==AudioService.browsableRootId||parentMediaId=='discover'||parentMediaId=='countries'||parentMediaId.startsWith('region:')||parentMediaId=='genres'){
      final p=await SharedPreferences.getInstance();await p.reload();
      final lang=p.getString('language')??'en';
      String tr(String en,String sv,String hr)=>lang=='sv'?sv:lang=='hr'?hr:en;
      if(parentMediaId=='genres'){
        return _genres.entries.map((entry)=>_folder('genre:'+entry.key,tr(entry.value[0],entry.value[1],entry.value[2]))).toList();
      }
      if(parentMediaId=='countries'||parentMediaId.startsWith('region:')){
        final cached=CountryCatalog.cached(p);
        if(parentMediaId=='countries'){
          unawaited(CountryCatalog.refresh(p).then((next){
            if(next.join()!=cached.join())refreshChildren('countries');
          }));
        }
        final home=p.getString(homeCountryKey)??'';
        MediaItem folder(String code)=>_folder('country:$code','${flagFor(code)}  ${countryLabel(code,lang)}');
        final codes=sortedCountries(cached,lang);
        final groups=countryGroups(codes,lang);
        if(parentMediaId=='countries'){
          return [
            if(countryLabels.containsKey(home))folder(home),
            for(final group in groups.entries)
              _folder('region:'+group.key,group.key),
          ];
        }
        return (groups[parentMediaId.substring(7)]??<String>[]).map(folder).toList();
      }
      final ids=parentMediaId=='discover'?carDiscoverFolders:carRootFolders;
      return ids.map((id)=>_folder(id,carFolderLabel(id,lang))).toList();
    }
    try{
      if(parentMediaId=='car_presets'){
        final p=await SharedPreferences.getInstance();await p.reload();
        return _remember('car_presets',presetStations(p.getStringList('car_presets')??[],await stored('favorites')));
      }
      if(parentMediaId==AudioService.recentRootId)return _remember('recent',await stored('recent'));
      if(parentMediaId=='favorites'||parentMediaId.startsWith('favgroup:')){
        final favorites=await stored('favorites');
        final p=await SharedPreferences.getInstance();await p.reload();
        Map<String,dynamic> groups={};
        try{final raw=p.get('favorite_groups');if(raw is String){final map=jsonDecode(raw);if(map is Map)groups=Map<String,dynamic>.from(map);}}catch(_){}
        if(parentMediaId=='favorites')return [...groups.keys.map((name)=>_folder('favgroup:'+name,name)),..._remember('favorites',favorites)];
        final rawIds=groups[parentMediaId.substring(9)];final ids=rawIds is List?rawIds.whereType<String>().toList():<String>[];
        return _remember(parentMediaId,favorites.where((s)=>ids.contains(s.id)).toList());
      }
      if(parentMediaId=='recent')return _remember(parentMediaId,await stored(parentMediaId));
      if(parentMediaId=='popular'){
        final fetched=_browseFetched['popular'];
        if(fetched!=null&&DateTime.now().difference(fetched)<const Duration(minutes:5))return _remember('popular',_browseLists['popular']??[]);
        final prefs=await SharedPreferences.getInstance();
        final home=prefs.getString(homeCountryKey)??'';
        final list=home.isEmpty?(await euPage(api,0)).stations:await api.search('',home);
        if((prefs.getString(homeCountryKey)??'')!=home)return await getChildren('popular');
        _browseFetched['popular']=DateTime.now();
        return _remember('popular',catalogResults(list,home:true,code:home));
      }
      if(parentMediaId.startsWith('country:')||parentMediaId.startsWith('genre:')){
        final value=parentMediaId.substring(parentMediaId.indexOf(':')+1);
        final country=parentMediaId.startsWith('country:');
        if(!(country?countryLabels:_genres).containsKey(value))return [];
        final cached=_browseLists[parentMediaId];
        final fetched=_browseFetched[parentMediaId];
        if(cached!=null&&fetched!=null&&DateTime.now().difference(fetched)<const Duration(minutes:5))return _remember(parentMediaId,cached);
        final list=await api.search('',country?value:'',tag:country?'':value);
        _browseFetched[parentMediaId]=DateTime.now();return _remember(parentMediaId,uniqueStations(list));
      }
      return [];
    }catch(_){return (_browseLists[parentMediaId]??[]).map((s)=>_browseItem(s,parentMediaId)).toList();}
  }
  @override Future<MediaItem?> getMediaItem(String mediaId) async {
    final scoped=CarStationId.parse(mediaId);
    if(scoped!=null){
      final cached=_browseLists[scoped.group];
      if(cached!=null){for(final s in cached){if(s.id==scoped.id)return _browseItem(s,scoped.group);}}
      final list=await getChildren(scoped.group);
      for(final m in list){if(m.id==mediaId)return m;}
      return null;
    }
    if(current?.id==mediaId)return item(current!);
    final cached=_browseStations[mediaId];if(cached!=null)return item(cached);
    for(final key in ['car_presets','favorites','recent','popular']){
      for(final m in await getChildren(key)){if(CarStationId.parse(m.id)?.id==mediaId)return m;}
    }
    return null;
  }
  String? _carAddress;
  Future<void> _automation(String id, String raw) async {
    final event=jsonDecode(raw) as Map<String,dynamic>;
    final address=event['address'] as String?;
    if(id=='wave:detach'){
      if(address==null || (_carAddress!=null && _carAddress!=address))return;
      _carAddress=null;
      if(event['stop']==true && !_alarmPlayback)await stop();
      return;
    }
    if(id=='wave:car'){
      if(address==null)return;
      _carAddress=address;
    }
    if(_alarmPlayback)return;
    if(id=='wave:schedule' && event['station']==null){
      await stop();
      return;
    }
    final intent=++_intentSerial;
    final prefs=await SharedPreferences.getInstance();
    final explicit=event['station'] as String?;
    final recent=await stored('recent');
    final favorites=await stored('favorites');
    final custom=await stored('custom_stations');
    if(intent!=_intentSerial || _alarmPlayback || (address!=null && address!=_carAddress))return;
    final selected=automationStation(fixed:explicit,
      remembered:address==null?null:prefs.getString('car_last_$address'),
      current:current,recent:recent,custom:custom);
    if(selected==null)return;
    if(_wanted && current?.id==selected.id && current?.url==selected.url){
      if(address!=null)await prefs.setString('car_last_$address',jsonEncode(selected.toJson()));
      return;
    }
    final queue=favorites.any((s)=>s.id==selected.id)?favorites:recent;
    await select(selected,[selected,...queue.where((s)=>s.id!=selected.id)]);
  }
  @override Future<void> playFromMediaId(String mediaId,[Map<String,dynamic>? extras]) async {
    final event=extras?['waveEvent'];
    if(event is String && const {'wave:car','wave:detach','wave:schedule'}.contains(mediaId)){
      try{await _automation(mediaId,event);}catch(_){print('WaveDrive: invalid playback event');}
      return;
    }
    final intent=++_intentSerial;
    final alarm=extras?['alarmStation'];
    if(alarm!=null){
      final s=alarm is String?Station.decodeOne(alarm):null;
      if(s!=null&&s.id==mediaId&&intent==_intentSerial)await select(s,[s],alarm:true);
      return;
    }
    final scoped=CarStationId.parse(mediaId);
    if(scoped!=null){
      final cachedList=_browseLists[scoped.group];
      // Directory browse selections should retain the exact visible snapshot.
      // Local lists must be re-read after favorite or preset changes.
      final entries=cachedList!=null&&(scoped.group=='popular'||scoped.group.startsWith('country:')||scoped.group.startsWith('genre:')||scoped.group=='search')?cachedList.map((s)=>_browseItem(s,scoped.group)).toList():await getChildren(scoped.group);
      if(intent!=_intentSerial)return;
      final list=entries.where((m)=>m.playable==true).map(station).toList();
      for(final s in list){if(s.id==scoped.id){await select(s,list,group:scoped.group);return;}}
      return;
    }
    // Local custom station definitions are authoritative over cached directory rows.
    if(mediaId.startsWith('custom:')){
      final local=await stored('custom_stations');
      if(intent!=_intentSerial)return;
      for(final s in local){if(s.id==mediaId){await select(s,local);return;}}
      return;
    }
    final cached=_browseStations[mediaId];
    if(cached!=null){
      final group=_browseLists.keys.firstWhere((key)=>_browseLists[key]!.any((s)=>s.id==mediaId),orElse:()=> '');
      final list=_browseLists[group]??[cached];
      await select(cached,list,group:group.isEmpty?null:group);return;
    }
    for(final key in ['favorites','recent','popular']){
      final list=await getChildren(key);
      if(intent!=_intentSerial)return;
      for(final m in list){if(CarStationId.parse(m.id)?.id==mediaId&&m.playable==true){await select(station(m),list.where((m)=>m.playable==true).map(station).toList(),group:key);return;}}
    }
  }
  @override Future<void> playMediaItem(MediaItem mediaItem) async {
    if(CarStationId.parse(mediaItem.id)!=null){await playFromMediaId(mediaItem.id);return;}
    await select(station(mediaItem),[station(mediaItem)]);
  }
  Future<void> select(Station s,List<Station> list,{String? group,bool alarm=false}) async {
    if(!s.valid)return;
    _alarmPlayback=alarm;
    ++_intentSerial;
    final generation=_newGeneration();
    _cancelTimers();_wanted=true;_keepPausedSession=true;_attempt=0;_failure=null;_recovering=false;_opening=true;
    if(current?.id!=s.id||current?.url!=s.url)_hasPlayed=false;
    _activeGroup=group;
    _replaceActive(list.take(100).any((entry)=>entry.id==s.id)?list:[s,...list]);
    _isFavorite=_favoriteCache.any((entry)=>entry.id==s.id);
    listening.observe(null,null,false);
    listening.newStation(s.id);
    _lastStreamUrl=null;_streamFailures=0;resolvedStream=null;
    current=s;nowPlaying.add(null);mediaItem.add(_playingItem(s));
    _broadcast();
    unawaited(_preparePlayingArtwork(s,generation));
    if(_liveResume.interrupted){await _pauseLive(retainFocus:true);return;}
    await _connect(s,generation);
  }
  Future<void> _rememberPlayed(Station s,int generation)=>_recentWrites.run(()async{
    if(!_valid(generation))return;
    try{
      final p=await SharedPreferences.getInstance();
      var entry=s;
      if(s.id.startsWith('custom:')){
        final local=await stored('custom_stations');
        final matches=local.where((x)=>x.id==s.id);
        if(matches.isEmpty)return;
        entry=matches.first;
      }
      final recent=[entry,...(await stored('recent')).where((x)=>x.id!=s.id)].take(50);
      if(!_valid(generation))return;
      final address=_carAddress;
      if(address!=null && !_alarmPlayback)await p.setString('car_last_$address',jsonEncode(entry.toJson()));
      await p.setString('recent',jsonEncode(recent.map((x)=>x.toJson()).toList()));
      refreshChildren('recent');historyChanged.add(historyChanged.value+1);
    }catch(e){print('WaveDrive: history update failed: $e');}
  });
  Future<void> _connect(Station s,int generation)=>_commands.run(()=>_connectLocked(s,generation));
  Future<void> _connectLocked(Station s,int generation) async {
    if(!_valid(generation))return;
    _opening=true;_recovering=true;_broadcast();
    final cancellation=Completer<void>();
    _loadCancellation=cancellation;
    try{
      await _closeStream();
      if(!_valid(generation))return;
      if(_offline){_opening=false;_recovering=true;_broadcast();_waitForNetwork(generation);return;}
      await _configurePlaybackAudio(_alarmPlayback);
      if(!_valid(generation))return;
      if(!_focusHeld){
        final granted=await session.setActive(true);
        _focusHeld=granted;
        if(!_valid(generation))return;
        if(!granted){
          _wanted=false;_alarmPlayback=false;_opening=false;_recovering=false;_keepPausedSession=true;
          await _restoreMediaAudio();
          if(generation==_generation)_broadcast();return;
        }
      }
      final candidate=await Future.any<Station>([
        _resolveStream(s,generation).catchError((Object _)=>s),
        cancellation.future.then((_)=>s),
      ]);
      if(!_valid(generation))return;
      _lastStreamUrl=candidate.url;
      final loaded=await Future.any<bool>([
        player.setUrl(candidate.url).then((_)=>true),
        cancellation.future.then((_)=>false),
      ]).timeout(const Duration(seconds:20));
      if(!loaded||!_valid(generation)){
        await player.stop();
        return;
      }
      resolvedStream=candidate;
      _subscribeMetadata(s,generation);
      unawaited(restoreEqualizer());
      if(!_valid(generation))return;
      _startPlayback(generation);
      unawaited(_rememberPlayed(s,generation));
    }catch(e){
      try{await _closeStream();}catch(_){}
      if(_valid(generation)){_opening=false;_scheduleRetry(generation,e.toString());}
    }finally{
      if(identical(_loadCancellation,cancellation))_loadCancellation=null;
      if(generation==_generation)_opening=false;
    }
  }
  void _subscribeMetadata(Station s,int generation){
    _icySub=player.icyMetadataStream.listen((metadata){
      if(!_valid(generation))return;
      final raw=metadata?.info?.title?.trim();
      final title=raw==null||raw.isEmpty?null:raw;
      if(nowPlaying.value==title)return;
      nowPlaying.add(title);
      mediaItem.add(_playingItem(current?.id==s.id?current!:s));
      _recordListening();
    },onError:(Object e){print('WaveDrive metadata unavailable');});
  }
  void _startPlayback(int generation){
    if(!_valid(generation))return;
    final playback=player.play();
    _opening=false;_recovering=false;
    unawaited(playback.catchError((Object e){_scheduleRetry(generation,e.toString());}));
    _observe(player.playerState);
  }
  @override Future<void> play() async {
    if(_liveResume.interrupted)return;
    final intent=++_intentSerial;
    final s=current;
    if(s==null){
      try{final recent=await stored('recent');if(intent==_intentSerial&&current==null&&recent.isNotEmpty)await select(recent.first,recent,group:'recent');}catch(e){print('WaveDrive: resume failed');}
      return;
    }
    if(_wanted&&(_opening||_recovering||player.playing))return;
    final generation=_newGeneration();
    _cancelTimers();_wanted=true;_keepPausedSession=true;_attempt=0;_failure=null;_opening=true;_recovering=false;_broadcast();
    _lastStreamUrl=null;_streamFailures=0;
    // Never call play on a paused decoder. Every resume obtains a fresh URL
    // load; live HLS starts at the server's live edge, HTTP radio reconnects.
    await _connect(s,generation);
  }
  Future<void> _pauseLive({required bool retainFocus}) async {
    if(!retainFocus)_alarmPlayback=false;
    ++_intentSerial;final generation=_newGeneration();
    _wanted=false;_keepPausedSession=true;_cancelTimers();_recovering=false;_opening=false;_failure=null;
    _setDucked(false);
    listening.observe(null,null,false);_broadcast();
    await _commands.run(()async{
      if(generation!=_generation)return;
      try{await _closeStream();}finally{
        if(!retainFocus&&generation==_generation){
          await _releaseFocus();
          if(generation==_generation)await _restoreMediaAudio();
        }
        if(generation==_generation)_broadcast();
      }
    });
  }
  @override Future<void> pause() async {
    _liveResume.cancel();
    await _pauseLive(retainFocus:false);
  }
  @override Future<void> stop() async {
    _alarmPlayback=false;
    _liveResume.cancel();
    ++_intentSerial;final generation=_newGeneration();
    setSleepTimer(null);
    _wanted=false;_keepPausedSession=false;_opening=false;_recovering=false;_failure=null;_cancelTimers();
    _setDucked(false);
    listening.observe(null,null,false);_broadcast();
    await _commands.run(()async{
      if(generation!=_generation)return;
      try{await _closeStream();}finally{
        if(generation==_generation){
          await _releaseFocus();
          if(generation==_generation)await _restoreMediaAudio();
          if(generation==_generation)await super.stop();
        }
      }
    });
  }
  Future<void> _skip(int delta) async {if(_active.isEmpty)return;final i=_active.indexWhere((s)=>s.id==current?.id);final next=i<0?(delta>0?0:_active.length-1):(i+delta+_active.length)%_active.length;await select(_active[next],_active,group:_activeGroup);}
  @override Future<void> skipToQueueItem(int index) async {if(index>=0&&index<_active.length)await select(_active[index],_active,group:_activeGroup);}
  @override Future<void> skipToNext()=>_skip(1);
  @override Future<void> skipToPrevious()=>_skip(-1);
  Future<void> restoreEqualizer() async {
    try{
      final p=await SharedPreferences.getInstance();
      final enabled=p.getBool('eq_enabled')??false;
      if(!enabled){await equalizer.setEnabled(false).timeout(const Duration(seconds:2));return;}
      final parameters=await equalizer.parameters.timeout(const Duration(seconds:3));
      final gains=p.getStringList('eq_gains')??[];
      for(final band in parameters.bands){
        if(band.index<gains.length)await band.setGain((double.tryParse(gains[band.index])??0).clamp(parameters.minDecibels,parameters.maxDecibels).toDouble()).timeout(const Duration(seconds:2));
      }
      await equalizer.setEnabled(true).timeout(const Duration(seconds:2));
    }catch(e){print('WaveDrive equalizer unavailable: $e');}
  }
  @override Future<List<MediaItem>> search(String query,[Map<String,dynamic>? extras]) async => _remember('search',uniqueStations(await api.search(query,'')));
}
