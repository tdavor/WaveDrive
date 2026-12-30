import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'radio_handler.dart';
import 'smart_stream.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'release_notes.dart';
import 'listening_store.dart';
import 'favorite_songs.dart';
import 'serial_commands.dart';
import 'update_service.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audio_session/audio_session.dart';
import 'radio_api.dart';
import 'country_catalog.dart';
import 'country_labels.dart';
import 'automation_policy.dart';
import 'car_media.dart';
import 'admob_footer.dart';

part 'features.dart';
part 'country_picker.dart';
part 'automation.dart';
part 'advanced_features.dart';

late RadioHandler radio;
const appVersion=String.fromEnvironment('WAVEDRIVE_APP_VERSION',defaultValue:'1.5.0');
// Only the unpublished, ad-free CI fixture uses this mode.
const updateTestFixture=bool.fromEnvironment('WAVEDRIVE_UPDATE_FIXTURE',defaultValue:false);
const privacyUrl='https://github.com/tdavor/WaveDrive/blob/main/docs/PRIVACY.md';
const playStoreBuild=bool.fromEnvironment('PLAY_STORE',defaultValue:false);
const donationUrl='https://buymeacoffee.com/wjkrddbhyx';
const brandLogo='assets/branding/wavedrive.webp';

Future<Uri?> prepareBrandArtwork() async {
  try{
    final dir=await getApplicationSupportDirectory();
    final file=File('${dir.path}/wavedrive_brand.webp');
    final data=await rootBundle.load(brandLogo);
    if(!await file.exists()||await file.length()!=data.lengthInBytes){
      await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes),flush:true);
    }
    return file.uri;
  }catch(e){debugPrint('WaveDrive artwork: $e');return null;}
}
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep the Flutter accessibility tree available to Android UIAutomator.
  // This handle deliberately lives for the lifetime of the CI fixture.
  if(updateTestFixture)WidgetsBinding.instance.ensureSemantics();
  // Limit decoded station art retained by Flutter. Visible images remain usable.
  PaintingBinding.instance.imageCache.maximumSizeBytes=32*1024*1024;
  PaintingBinding.instance.imageCache.maximumSize=150;
  Uri? fallbackArt;
  try{final dir=await getApplicationSupportDirectory().timeout(const Duration(seconds:1));fallbackArt=File('${dir.path}/wavedrive_brand.webp').uri;}catch(_){}
  // Native provider supplies packaged fallback artwork immediately. Do not
  // delay the media-service handshake waiting for artwork file writes.
  unawaited(prepareBrandArtwork());
  final session=await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());
  radio=await AudioService.init(builder:()=>RadioHandler(session:session,fallbackArt:fallbackArt),config:const AudioServiceConfig(androidNotificationChannelId:'com.wavedrive.radio.media',androidNotificationChannelName:'WaveDrive media playback',androidNotificationIcon:'drawable/ic_wavedrive_notification',androidNotificationClickStartsActivity:true,androidNotificationOngoing:false,androidStopForegroundOnPause:false));
  unawaited(radio.initializeCar());
  runApp(const MaterialApp(debugShowCheckedModeBanner:false,home:WaveSplash()));
}
class WaveSplash extends StatefulWidget {
  const WaveSplash({super.key});
  @override State<WaveSplash> createState()=>_WaveSplashState();
}
class _WaveSplashState extends State<WaveSplash> {
  Timer? _timer;
  @override void initState(){
    super.initState();
    _timer=Timer(const Duration(milliseconds:500),(){
      if(!mounted)return;
      Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
        pageBuilder:(_,__,___)=>const RadioHome(),
        transitionDuration:const Duration(milliseconds:200),
        transitionsBuilder:(_,animation,__,child)=>FadeTransition(opacity:animation,child:child),
      ));
    });
  }
  @override void dispose(){_timer?.cancel();super.dispose();}
  @override Widget build(BuildContext context)=>const AnnotatedRegion<SystemUiOverlayStyle>(
    value:SystemUiOverlayStyle(statusBarColor:Colors.black,systemNavigationBarColor:Colors.black,statusBarIconBrightness:Brightness.light,systemNavigationBarIconBrightness:Brightness.light),
    child:Scaffold(
      backgroundColor:Colors.black,
      body:SizedBox.expand(child:Image(image:AssetImage(brandLogo),fit:BoxFit.contain)),
    ),
  );
}
class RadioHome extends StatefulWidget {
  const RadioHome({super.key});
  @override State<RadioHome> createState()=>_RadioHomeState();
}
class _RadioHomeState extends State<RadioHome> with WidgetsBindingObserver {
  final api=RadioApi(), query=TextEditingController();
  List<Station> stations=[], favorites=[], recent=[], customStations=[];
  Map<String,List<String>> favoriteGroups={};
  String? selectedGroup;
  Station? current;
  String country='',lang='en',error='';
  int tab=0, request=0;
  int _homeReset=0;
  String _homeCountry='';
  bool _needsCountry=false, _homeView=true;
  bool get _recommendations=>_homeView && _lastQuery.isEmpty;
  bool _canLoadMore=false, _fetchingMore=false;
  int _nextOffset=0;
  String _lastQuery='';
  final _songHistoryQuery=TextEditingController();
  String _songHistoryFilter='';
  List<Map<String,dynamic>> _songHistoryRows=[];
  bool _songHistoryLoading=false;
  int _songHistoryRequest=0;
  final _favoriteSongs=ValueNotifier<List<FavoriteSong>>([]);
  final _favoriteSongWrites=SerialCommands();
  bool _favoriteSongsReady=false,_showFavoriteSongs=false;
  String _favoriteSongsSort='newest';
  void selectTab(int index){
    if(index==0){
      FocusManager.instance.primaryFocus?.unfocus();
      // A Home tap always resets the search, even if Home is already selected.
      query.clear();
      setState((){
        tab=0;
        country=_homeCountry;
        _homeView=true;
        stations=[];
        error='';
        loading=true;
        _homeReset++;
      });
      // search() synchronously cancels the previous request and advances its
      // request ID before awaiting the saved home country's stations.
      unawaited(search());
      return;
    }
    setState(()=>tab=index);
    if(index==3)unawaited(loadSongHistory());
  }
  SearchCancellation? _searchCancellation;
  final _prefsWrites=SerialCommands();
  void refreshHome(VoidCallback action){if(mounted)setState(action);}
  bool loading=false;
  String tr(String en,String sv,String hr)=>lang=='sv'?sv:lang=='hr'?hr:en;
  StreamSubscription<MediaItem?>? mediaSub;
  StreamSubscription<int>? historySub;
  StreamSubscription<List<Station>?>? favoritesSub;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);init();mediaSub=radio.mediaItem.listen((m){if(m!=null&&mounted){final next=radio.station(m),old=current;if(old==null||old.id!=next.id||old.name!=next.name||old.url!=next.url||old.logo!=next.logo||old.country!=next.country||old.codec!=next.codec||old.bitrate!=next.bitrate){setState(()=>current=next);}}});historySub=radio.historyChanged.listen((_) {radio.stored('recent').then((v){if(mounted)setState(()=>recent=v);});});favoritesSub=radio.favoritesChanged.listen((v){if(v!=null&&mounted)setState(()=>favorites=List.of(v));});}
  bool _preferencesReady=false,_phoneStartupDone=false;
  bool autoResume=false;
  String appearanceMode='dark';
  int accentIndex=0;
  final accentPalette=const [Color(0xff38bdf8),Color(0xff34d399),Color(0xfffbbf24),Color(0xfff472b6),Color(0xffa78bfa),Color(0xfffb923c)];
  bool get lightTheme=>appearanceMode=='light'||(appearanceMode=='system'&&WidgetsBinding.instance.platformDispatcher.platformBrightness==Brightness.light);
  Color get cyan=>lightTheme?Color.lerp(accentPalette[accentIndex],Colors.black,.38)!:accentPalette[accentIndex];
  Color get background=>lightTheme?const Color(0xfff8fafc):appearanceMode=='black'?Colors.black:const Color(0xff101520);
  Color get panel=>lightTheme?const Color(0xffe6edf3):appearanceMode=='black'?const Color(0xff161616):const Color(0xff202937);
  Color get muted=>lightTheme?Colors.black54:Colors.white60;
  Color get mutedStrong=>lightTheme?Colors.black87:Colors.white70;
  Color get miniPanel=>lightTheme?const Color(0xffdce9f1):appearanceMode=='black'?const Color(0xff171717):const Color(0xff26364a);
  @override void didChangePlatformBrightness(){if(mounted&&appearanceMode=='system')setState((){});}

  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed){
      unawaited(_phoneStartup());
      unawaited(_presentReadyUpdate());
      if(_deferredUpdate!=null)unawaited(checkUpdate());
    }
  }
  Future<void> _phoneStartup() async {
    if(!mounted||!_preferencesReady||_phoneStartupDone||WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed)return;
    _phoneStartupDone=true;
    if(updateTestFixture){
      // The update test exercises the real production updater, not the
      // unrelated release-notes, battery and station-directory startup UI.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if(!mounted)return;
        await checkUpdate(manual:true);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    if(autoResume&&recent.isNotEmpty&&radio.current==null){unawaited(radio.select(recent.first,List<Station>.of(recent)));}
    if(_needsCountry){
      await _changeHome(welcome:true);
      if(!mounted)return;
    }
    unawaited(startupChecks());
    await search();
  }
  bool checkingUpdate=false;
  final updater=UpdateService();
  Future<void> init() async {
    SharedPreferences p;
    try{p=await SharedPreferences.getInstance();}catch(e){if(mounted){_preferencesReady=true;await _phoneStartup();}return;}
    List<Station> read(String key){
      final raw=p.get(key);
      if(raw is! String)return [];
      final result=Station.decodeList(raw);
      // Preserve the original value locally for recovery before any later save.
      try{final parsed=jsonDecode(raw);if(parsed is! List||parsed.length!=result.length){if(!p.containsKey('recovery_'+key))unawaited(p.setString('recovery_'+key,raw));}}
      catch(_){if(!p.containsKey('recovery_'+key))unawaited(p.setString('recovery_'+key,raw));}
      return result;
    }
    if(!mounted)return;
    final savedCountry=p.get(homeCountryKey);
    _needsCountry=savedCountry is! String || (savedCountry.isNotEmpty&&!countryLabels.containsKey(savedCountry));
    if(!_needsCountry)country=_homeCountry=savedCountry as String;
    _favoriteSongs.value=FavoriteSongsStore.read(p);
    _favoriteSongsReady=true;
    setState((){favorites=read('favorites');recent=read('recent');customStations=read('custom_stations');lang=p.get('language') is String?p.get('language') as String:'en';autoResume=p.get('auto_resume')==true;
      final mode=p.get('appearance_mode')??'dark';appearanceMode=['dark','black','light','system'].contains(mode)?mode as String:'dark';
      accentIndex=(p.get('appearance_accent') is int?p.get('appearance_accent') as int:0).clamp(0,accentPalette.length-1).toInt();
    });
    final rawGroups=p.get('favorite_groups');
    if(rawGroups is String){
      try{
        final map=jsonDecode(rawGroups);
        if(map is! Map)throw const FormatException('Invalid groups');
        favoriteGroups={for(final e in map.entries)if(e.key is String&&e.value is List)e.key as String:(e.value as List).whereType<String>().toList()};
        if(favoriteGroups.length!=map.length&&!p.containsKey('recovery_favorite_groups'))unawaited(p.setString('recovery_favorite_groups',rawGroups));
      }catch(_){if(!p.containsKey('recovery_favorite_groups'))unawaited(p.setString('recovery_favorite_groups',rawGroups));}
    }
    _preferencesReady=true;
    await _phoneStartup();
  }
  static const _batteryChannel=MethodChannel('wavedrive/update');
  bool _batteryDialogOpen=false;
  Future<void> startupChecks() async {
    await showWhatsNew();
    await checkUpdate();
    if(!mounted||_updateAttempted||WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed)return;
    await batterySetup();
  }
  Future<void> batterySetup({bool manual=false}) async {
    if(_batteryDialogOpen||!mounted)return;
    _batteryDialogOpen=true;
    try{
      final prefs=await SharedPreferences.getInstance();
      if(!manual&&(prefs.getBool('battery_help_seen')??false))return;
      final status=await _batteryChannel.invokeMapMethod<String,dynamic>('batteryStatus');
      if(!mounted||status==null)return;
      final exempt=status['exempt']==true;
      final restricted=status['restricted']==true;
      if(!manual&&exempt&&!restricted){await prefs.setBool('battery_help_seen',true);return;}
      if(WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed)return;
      final open=await showDialog<bool>(context:context,builder:(ctx)=>Theme(data:radioTheme,child:AlertDialog(
        title:Text(tr('Background playback','Uppspelning i bakgrunden','Reprodukcija u pozadini')),
        content:Text(exempt&&!restricted
          ?tr('Android currently reports no battery restriction for WaveDrive. You can review your battery settings.','Android rapporterar inga batteribegränsningar för WaveDrive. Du kan kontrollera inställningarna.','Android trenutačno ne prijavljuje ograničenja baterije za WaveDrive. Postavke možete provjeriti.')
          :tr('If radio stops when the screen is off, open app settings and allow background battery usage. Choose Unrestricted if available. This is optional and may increase battery use.','Om radion stannar när skärmen är släckt, öppna appinställningarna och tillåt batterianvändning i bakgrunden. Välj Obegränsad om alternativet finns. Det är frivilligt och kan öka batteriförbrukningen.','Ako radio prestaje svirati kada je zaslon ugašen, otvorite postavke aplikacije i dopustite korištenje baterije u pozadini. Odaberite Neograničeno ako je dostupno. Ovo nije obavezno i može povećati potrošnju baterije.')),
        actions:[
          TextButton(onPressed:()=>Navigator.of(ctx).pop(false),child:Text(tr('Later','Senare','Kasnije'))),
          TextButton(onPressed:()=>Navigator.of(ctx).pop(true),child:Text(tr('Open settings','Öppna inställningar','Otvori postavke')))
        ]
      )));
      await prefs.setBool('battery_help_seen',true);
      if(open==true&&mounted)await _batteryChannel.invokeMethod<bool>('batterySettings');
    }catch(e){debugPrint('WaveDrive battery setup: $e');}
    finally{_batteryDialogOpen=false;}
  }
  Future<void> save(){
    final language=lang;
    return _prefsWrites.run(()async{
      final p=await SharedPreferences.getInstance();
      await p.setString('language',language);await radio.setCarLanguage(language);
      radio.refreshChildren('favorites');
      for(final name in favoriteGroups.keys)radio.refreshChildren('favgroup:'+name);
    });
  }
  Future<void> search() async {
    _searchCancellation?.cancel();
    final cancellation=SearchCancellation();_searchCancellation=cancellation;
    final id=++request;
    setState((){
      loading=true;error='';_canLoadMore=false;_fetchingMore=false;
      _lastQuery=query.text.trim();
      _nextOffset=0;
      stations=[];
    });
    final term=_lastQuery.toLowerCase();
    final local=customStations.where((s)=>(term.isEmpty||s.name.toLowerCase().contains(term))&&
      (country.isEmpty||countryMatches(country,s.country,exact:true))).toList();
    try {
      final page=_recommendations&&country.isEmpty
        ? await euPage(api,0,cancellation:cancellation)
        : await api.page(_lastQuery,country,cancellation:cancellation);
      if(mounted&&id==request)setState((){
        stations=catalogResults([...local,...page.stations],home:_recommendations,code:country);
        _nextOffset=page.count;
        _canLoadMore=page.count>=RadioApi.pageSize;
      });
    }catch(_){
      if(mounted&&id==request)setState((){
        stations=catalogResults(local,home:_recommendations,code:country);
        if(local.isEmpty)error=tr('Directory unavailable','Radiokatalogen är otillgänglig','Katalog nije dostupan');
      });
    }finally{if(mounted&&id==request)setState(()=>loading=false);}
  }
  Future<void> _loadMore()async{
    if(_fetchingMore||loading||!_canLoadMore)return;
    if(query.text.trim()!=_lastQuery){await search();return;}
    final id=request;
    final cancellation=SearchCancellation();
    _searchCancellation=cancellation;
    setState(()=>_fetchingMore=true);
    try{
      final page=_recommendations&&country.isEmpty
        ? await euPage(api,_nextOffset,cancellation:cancellation)
        : await api.page(_lastQuery,country,offset:_nextOffset,cancellation:cancellation);
      if(mounted&&id==request)setState((){
        stations=catalogResults([...stations,...page.stations],home:_recommendations,code:country);
        _nextOffset+=page.count;
        _canLoadMore=page.count>=RadioApi.pageSize;
      });
    }catch(_){
      if(mounted&&id==request)_notice(tr('Could not load more stations','Kunde inte hämta fler stationer','Učitavanje dodatnih stanica nije uspjelo'));
    }finally{if(mounted&&id==request)setState(()=>_fetchingMore=false);}
  }
  Future<void> play(Station s) async {
    setState((){current=s;error='';});
    try {
      final list=tab==1?(selectedGroup==null?favorites:favorites.where((x)=>favoriteGroups[selectedGroup]?.contains(x.id)==true).toList()):tab==2?recent:stations;
      await radio.select(s,list.any((x)=>x.id==s.id)?list:[s,...list],group:tab==1?(selectedGroup==null?'favorites':'favgroup:$selectedGroup'):tab==2?'recent':null);
      final updated=await radio.stored('recent');if(mounted)setState(()=>recent=updated);
    }catch(_){if(mounted&&current==s)setState(()=>error=tr('Stream unavailable','Strömmen är otillgänglig','Stream nije dostupan'));}
  }
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);_searchCancellation?.cancel();mediaSub?.cancel();historySub?.cancel();favoritesSub?.cancel();query.dispose();_songHistoryQuery.dispose();_favoriteSongs.dispose();super.dispose();}
  Widget artwork(Station s,{double size=52})=>ClipRRect(borderRadius:BorderRadius.circular(12),child:Container(width:size,height:size,color:panel,child:s.logo.startsWith('http')?Image.network(s.logo,cacheWidth:(size*3).round(),cacheHeight:(size*3).round(),fit:BoxFit.contain,errorBuilder:(_,__,___)=>Image.asset(brandLogo,fit:BoxFit.contain)):Image.asset(brandLogo,fit:BoxFit.contain)));
  void chooseCountry(String c){setState((){country=c;_homeView=false;});search();}
  void skip(int delta){unawaited(delta<0?radio.skipToPrevious():radio.skipToNext());}
  ThemeData get radioTheme=>(lightTheme?ThemeData.light(useMaterial3:true):ThemeData.dark(useMaterial3:true)).copyWith(scaffoldBackgroundColor:background,colorScheme:ColorScheme.fromSeed(seedColor:accentPalette[accentIndex],brightness:lightTheme?Brightness.light:Brightness.dark));
  bool _updateReady=false,_updateAttempted=false,_presentingUpdate=false;
  WaveUpdate? _pendingUpdate;
  WaveUpdate? _deferredUpdate;
  Future<void> _updateFailure(Object error,WaveUpdate? update) async {
    debugPrint('WaveDrive update: $error');
    if(!mounted)return;
    final detail=error is PlatformException
      ?[error.code,if(error.message!=null)error.message!].join(': ')
      :error.toString();
    final manual=await showDialog<bool>(context:context,builder:(ctx)=>Theme(data:radioTheme,child:AlertDialog(
      title:Text(tr('Update failed','Uppdateringen misslyckades','Nadogradnja nije uspjela')),
      content:Text(tr('Your existing installation and favorites are unchanged. You can try again or download the APK manually.','Din befintliga installation och dina favoriter är oförändrade. Försök igen eller hämta APK-filen manuellt.','Postojeća instalacija i favoriti nisu promijenjeni. Pokušaj ponovno ili ručno preuzmi APK.')+'\n\n'+detail),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('Close','Stäng','Zatvori'))),
        if(update!=null)FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('Download APK','Hämta APK','Preuzmi APK'))),
      ],
    )));
    if(manual==true&&update!=null&&mounted){
      try{if(await launchUrl(Uri.parse(update.url),mode:LaunchMode.externalApplication))return;}catch(_){}
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('Could not open download link','Kunde inte öppna nedladdningslänken','Nije moguće otvoriti poveznicu za preuzimanje'))));
    }
  }
  Future<void> _presentReadyUpdate() async {
    if(playStoreBuild||!mounted||!_updateReady||_presentingUpdate||
        WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed)return;
    _updateReady=false;
    _presentingUpdate=true;
    final update=_pendingUpdate;
    try{
      final navigator=Navigator.of(context,rootNavigator:true);
      final route=DialogRoute<void>(context:context,barrierDismissible:false,builder:(ctx)=>PopScope(canPop:false,child:Theme(data:radioTheme,child:AlertDialog(
        title:Text(tr('Preparing installation','Förbereder installation','Priprema instalacije')),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          const LinearProgressIndicator(),
          const SizedBox(height:12),
          Text(tr('Waiting for Android installation confirmation…','Väntar på Androids installationsbekräftelse…','Čeka se Androidova potvrda instalacije…')),
        ]),
      ))));
      unawaited(navigator.push(route));
      String? status;
      try{
        status=await updater.install();
      }finally{
        if(route.isActive&&navigator.mounted)navigator.removeRoute(route);
        await route.completed;
      }
      if(status!='permission'&&status!='installer'&&status!='installed')throw StateError('Unknown installation status: $status');
      if(mounted&&status=='permission'){
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('Allow installs from WaveDrive in Android settings, then return.','Tillåt installationer från WaveDrive i Androids inställningar och gå tillbaka.','Dopusti instalaciju iz WaveDrivea u Android postavkama i vrati se.'))));
      }
    }catch(e){
      await _updateFailure(e,update);
    }finally{_presentingUpdate=false;}
  }
  Future<void> _downloadVisible(WaveUpdate update) async {
    final progress=ValueNotifier<double?>(0);
    final navigator=Navigator.of(context,rootNavigator:true);
    final route=DialogRoute<void>(context:context,barrierDismissible:false,builder:(ctx)=>PopScope(canPop:false,child:Theme(data:radioTheme,child:AlertDialog(
      title:Text(tr('Downloading update','Hämtar uppdatering','Preuzimanje nadogradnje')),
      content:ValueListenableBuilder<double?>(valueListenable:progress,builder:(ctx,value,_)=>Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        LinearProgressIndicator(value:value==1?null:value),
        const SizedBox(height:12),
        Text(value==1?tr('Verifying APK…','Kontrollerar APK…','Provjera APK paketa…'):
          value==null?tr('Preparing…','Förbereder…','Priprema…'):
          '${(value*100).round()}%  ·  ${((update.size??0)*value/1000000).toStringAsFixed(1)} / ${((update.size??0)/1000000).toStringAsFixed(1)} MB'),
      ])),
    ))));
    unawaited(navigator.push(route));
    try{
      await updater.download(update,onProgress:(value)=>progress.value=value);
    }finally{
      if(route.isActive&&navigator.mounted)navigator.removeRoute(route);
      // The removed route may still finish its transition.
      await route.completed;
      progress.dispose();
    }
  }
  Future<void> checkUpdate({bool manual=false}) async {
    if(playStoreBuild||checkingUpdate||_presentingUpdate)return;
    if(_updateReady){await _presentReadyUpdate();return;}
    checkingUpdate=true;
    WaveUpdate? update;
    try{
      update=_deferredUpdate??await updater.check(appVersion);
      if(!mounted)return;
      if(update==null){
        if(manual)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('You have the latest version','Du har senaste versionen','Imate najnoviju verziju'))));
        return;
      }
      if(WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed){_deferredUpdate=update;return;}
      _deferredUpdate=null;
      final selected=update;
      final approved=await showDialog<bool>(
        context:context,
        builder:(ctx)=>Theme(data:radioTheme,child:AlertDialog(
          title:Text(tr('Update available','Uppdatering tillgänglig','Dostupna nadogradnja')),
          content:Text(tr('Install WaveDrive ${selected.version}? Your settings and favorites are preserved. Android may ask you to confirm installation.','Installera WaveDrive ${selected.version}? Dina inställningar och favoriter behålls. Android kan be dig bekräfta installationen.','Instalirati WaveDrive ${selected.version}? Postavke i favoriti ostaju sačuvani. Android može tražiti potvrdu instalacije.')),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr('Later','Senare','Kasnije'))),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr('Update now','Uppdatera nu','Nadogradi sada'))),
          ],
        )),
      );
      if(approved!=true||!mounted)return;
      _updateAttempted=true;
      _pendingUpdate=selected;
      await _downloadVisible(selected);
      if(!mounted)return;
      _updateReady=true;
      await _presentReadyUpdate();
    }catch(e){
      if(mounted&&(manual||_updateAttempted))await _updateFailure(e,update);
    }finally{checkingUpdate=false;}
  }
  Future<void> showSettings() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(routeContext)=>StatefulBuilder(builder:(ctx,refresh){
      return Theme(data:radioTheme,child:Scaffold(
        appBar:AppBar(title:Text(tr('Settings','Inställningar','Postavke'))),
      bottomNavigationBar:const WaveAdFooter(),
        body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
          Text(tr('Playback','Uppspelning','Reprodukcija'),style:TextStyle(color:cyan,fontWeight:FontWeight.bold)),
          StreamBuilder<DateTime?>(stream:radio.sleepDeadline,initialData:radio.sleepDeadline.value,builder:(context,snapshot){
            final deadline=snapshot.data;
            return ListTile(
              leading:Icon(Icons.bedtime_outlined,color:cyan),
              title:Text(tr('Sleep timer','Insomningstimer','Timer za spavanje')),
              subtitle:deadline==null?Text(tr('Off','Av','Isključeno')):StreamBuilder<int>(
                stream:Stream.periodic(const Duration(seconds:1),(i)=>i),
                builder:(context,_) {
                  final seconds=deadline.difference(DateTime.now()).inSeconds.clamp(0,86400).toInt();
                  final min=seconds~/60;final sec=seconds%60;
                  return Text('$min:${sec.toString().padLeft(2,'0')}');
                }),
              trailing:const Icon(Icons.chevron_right),
              onTap:() async {
                final selected=await showDialog<int>(context:ctx,builder:(dialogContext)=>Theme(data:radioTheme,child:SimpleDialog(
                  title:Text(tr('Stop radio after','Stoppa radion efter','Zaustavi radio nakon')),
                  children:[for(final minutes in [15,30,60,90])SimpleDialogOption(onPressed:()=>Navigator.pop(dialogContext,minutes),child:Text('$minutes min')),
                    SimpleDialogOption(onPressed:()=>Navigator.pop(dialogContext,0),child:Text(tr('Turn off timer','Stäng av timer','Isključi timer')))]
                )));
                if(selected!=null)radio.setSleepTimer(selected==0?null:Duration(minutes:selected));
              },
            );
          }),
          SwitchListTile(
            secondary:Icon(Icons.play_circle_outline,color:cyan),
            title:Text(tr('Auto resume','Automatisk återupptagning','Automatski nastavak')),
            subtitle:Text(tr('Play the last station when WaveDrive starts','Spela senaste stationen när WaveDrive startar','Pokreni posljednju stanicu pri otvaranju WaveDrivea')),
            value:autoResume,
            onChanged:(value) async {
              if(!mounted)return;
              setState(()=>autoResume=value);refresh((){});
              final prefs=await SharedPreferences.getInstance();await prefs.setBool('auto_resume',value);
            },
          ),
          ListTile(leading:Icon(Icons.event_repeat,color:cyan),title:Text(scheduleTitle),onTap:schedulePage),
          ListTile(leading:Icon(Icons.alarm,color:cyan),title:Text(tr('Radio alarm','Radioalarm','Radio alarm')),onTap:radioAlarmPage),
          ListTile(leading:Icon(Icons.equalizer,color:cyan),title:const Text('Equalizer'),onTap:equalizerPage),
          ListTile(leading:Icon(Icons.folder_copy_outlined,color:cyan),title:Text(tr('Favorite groups','Favoritgrupper','Grupe favorita')),onTap:favoriteGroupsPage),
          ListTile(leading:Icon(Icons.network_check,color:cyan),title:const Text('Smart Stream'),subtitle:Text(tr('Backup streams and mobile data','Reservströmmar och mobildata','Rezervni streamovi i mobilni podaci')),onTap:smartStreamSettings),
          ListTile(leading:Icon(Icons.directions_car_outlined,color:cyan),title:Text(tr('Car presets','Bilfavoriter','Auto stanice')),subtitle:Text(tr('Choose up to 10 favorites for Android Auto','Välj upp till 10 favoriter för Android Auto','Odaberi do 10 favorita za Android Auto')),onTap:carPresetsPage),
          ListTile(leading:Icon(Icons.directions_car_outlined,color:cyan),title:Text(tr('Driving mode','Körläge','Driving Mode')),onTap:drivingPage),
          ListTile(leading:Icon(Icons.widgets_outlined,color:cyan),title:Text(tr('Home screen widget','Startskärmswidget','Widget početnog zaslona')),subtitle:Text(tr('Long-press the Android home screen, choose Widgets and WaveDrive.','Håll ned på Androids startskärm, välj Widgetar och WaveDrive.','Dugo pritisni početni zaslon Androida, odaberi Widgeti i WaveDrive.'))),
          ListTile(leading:Icon(Icons.bar_chart,color:cyan),title:Text(tr('Listening statistics','Lyssningsstatistik','Statistika slušanja')),onTap:listeningStatisticsPage),
          ListTile(leading:Icon(Icons.add_circle_outline,color:cyan),title:Text(tr('Custom stations','Egna stationer','Vlastite stanice')),onTap:customStationsPage),
          ListTile(leading:Icon(Icons.bluetooth_audio,color:cyan),title:const Text('Smart Car Mode'),subtitle:Text(tr('Bluetooth profiles','Bluetooth-profiler','Bluetooth profili')),onTap:bluetoothPage),
          ListTile(leading:Icon(Icons.info_outline,color:cyan),title:Text(tr('Stream information','Ströminformation','Informacije o streamu')),onTap:current==null?null:()=>streamInfo(current!)),
          ListTile(leading:Icon(Icons.palette_outlined,color:cyan),title:Text(tr('Appearance','Utseende','Izgled')),onTap:()async{await appearancePage();if(ctx.mounted)refresh((){});}),
          ListTile(leading:Icon(Icons.new_releases_outlined,color:cyan),title:Text(tr("What's new","Nyheter","Što je novo")),onTap:()=>showWhatsNew(manual:true)),
          const Divider(),
          Text(tr('General','Allmänt','Općenito'),style:TextStyle(color:cyan,fontWeight:FontWeight.bold)),
          ListTile(leading:Icon(Icons.public,color:cyan),title:Text(_homeTitle),subtitle:Text(_countryText(_homeCountry,home:true)),
            trailing:const Icon(Icons.chevron_right),onTap:()async{
              await _changeHome();
              if(ctx.mounted)refresh((){});
            }),
          ListTile(leading:Icon(Icons.language,color:cyan),title:Text(tr('Language','Språk','Jezik')),trailing:DropdownButton<String>(
            value:lang,items:const [DropdownMenuItem(value:'en',child:Text('English')),DropdownMenuItem(value:'sv',child:Text('Svenska')),DropdownMenuItem(value:'hr',child:Text('Hrvatski'))],
            onChanged:(value){if(value==null||!mounted)return;setState(()=>lang=value);refresh((){});unawaited(save());},
          )),
          ListTile(leading:Icon(Icons.battery_charging_full,color:cyan),title:Text(tr('Battery settings','Batteriinställningar','Postavke baterije')),onTap:(){Navigator.pop(routeContext);unawaited(batterySetup(manual:true));}),
          if(!playStoreBuild)ListTile(leading:Icon(Icons.system_update,color:cyan),title:Text(tr('Check for updates','Sök uppdateringar','Provjeri nadogradnje')),onTap:(){Navigator.pop(routeContext);unawaited(checkUpdate(manual:true));}),
          const Divider(),
          Text(tr('Support','Stöd','Podrška'),style:TextStyle(color:cyan,fontWeight:FontWeight.bold)),
          ListTile(
            leading:Icon(Icons.coffee_outlined,color:cyan),
            title:const Text('Buy Me a Coffee'),
            subtitle:Text(tr('Support WaveDrive voluntarily','Stöd WaveDrive frivilligt','Dobrovoljno podrži WaveDrive')),
            trailing:const Icon(Icons.open_in_new),
            onTap:() async {
              try{if(await launchUrl(Uri.parse(donationUrl),mode:LaunchMode.externalApplication))return;}catch(_){}
              if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Could not open link','Kunde inte öppna länken','Poveznica se ne može otvoriti'))));
            },
          ),
          if(waveAdsEnabled)ValueListenableBuilder<bool>(
            valueListenable:waveAds.privacyRequired,builder:(ctx,privacyRequired,_)=>privacyRequired?ListTile(
              leading:Icon(Icons.privacy_tip_outlined,color:cyan),
              title:Text(tr('Ad privacy choices','Integritetsval för annonser','Privatnost oglasa')),
              onTap:()async{
                final ok=await waveAds.showPrivacyOptions();
                if(!ok&&ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Privacy options unavailable','Integritetsval är inte tillgängliga','Postavke privatnosti nisu dostupne'))));
              },
            ):const SizedBox.shrink(),
          ),
          ListTile(leading:Icon(Icons.privacy_tip_outlined,color:cyan),title:Text(tr('Privacy policy','Integritetspolicy','Pravila privatnosti')),trailing:const Icon(Icons.open_in_new),onTap:() async {
            try{if(await launchUrl(Uri.parse(privacyUrl),mode:LaunchMode.externalApplication))return;}catch(_){}
            if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Could not open link','Kunde inte öppna länken','Poveznica se ne može otvoriti'))));
          }),
          ListTile(leading:Icon(Icons.info_outline,color:cyan),title:Text(tr('About','Om','O aplikaciji')),onTap:(){Navigator.pop(routeContext);showAbout();})
        ])),
      ));
    })));
  }
  void showAbout(){
    showDialog<void>(context:context,builder:(_)=>Theme(data:radioTheme,child:AlertDialog(
      title:Text(tr('About WaveDrive','Om WaveDrive','O WaveDriveu')),
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        ClipRRect(borderRadius:BorderRadius.circular(14),child:Image.asset(brandLogo,width:96,height:96,fit:BoxFit.contain)),const SizedBox(height:16),
        Text('WaveDrive',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
        Text('Your road. Your radio.'),SizedBox(height:16),
        Text(tr('Version','Version','Verzija')+': '+appVersion),const SizedBox(height:8),Text(tr('Author','Författare','Autor')+': t.davor@gmail.com')
      ]),
      actions:[TextButton(onPressed:(){Navigator.of(context,rootNavigator:true).pop();unawaited(batterySetup(manual:true));},child:Text(tr('Battery settings','Batteriinställningar','Postavke baterije'))),if(!playStoreBuild)TextButton(onPressed:(){Navigator.of(context,rootNavigator:true).pop();unawaited(checkUpdate(manual:true));},child:Text(tr('Check for updates','Sök uppdateringar','Provjeri nadogradnje'))),TextButton(onPressed:()=>Navigator.of(context,rootNavigator:true).pop(),child:Text(tr('Close','Stäng','Zatvori')))]
    )));
  }
  void openPlayer([Station? selected]){
    if(selected!=null&&(selected.id!=radio.current?.id||selected.url!=radio.current?.url)){unawaited(play(selected));}
    else if(selected!=null&&!radio.playbackState.value.playing){unawaited(radio.play());}
    Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>Theme(data:radioTheme,child:Scaffold(
      appBar:AppBar(backgroundColor:background,title:Text(tr('Now playing','Spelas nu','Trenutno svira'))),
      bottomNavigationBar:const WaveAdFooter(),
      body:SafeArea(child:StreamBuilder<MediaItem?>(stream:radio.mediaItem,initialData:radio.mediaItem.value,builder:(context,snapshot){
        final m=snapshot.data;
        final s=m==null?selected??current:radio.station(m);
        if(s==null)return const SizedBox.shrink();
        final raw=m?.extras?['trackText'];
        final song=raw is String&&FavoriteSong.validTitle(raw,s.name)?raw:null;
        return LayoutBuilder(builder:(context,limits)=>SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:BoxConstraints(minHeight:limits.maxHeight>48?limits.maxHeight-48:0),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
          Row(mainAxisAlignment:MainAxisAlignment.center,children:[Icon(Icons.circle,color:cyan,size:9),SizedBox(width:6),Text('LIVE',style:TextStyle(color:cyan,letterSpacing:2,fontWeight:FontWeight.bold))]),
          const SizedBox(height:28),
          artwork(s,size:(limits.maxWidth-48).clamp(100.0,300.0).toDouble()),
          const SizedBox(height:28),
          Text(s.name,textAlign:TextAlign.center,style:const TextStyle(fontSize:28,fontWeight:FontWeight.w800)),
          const SizedBox(height:6),Text(s.country,style:TextStyle(color:muted)),
          TextButton.icon(onPressed:()=>shareStation(s),icon:const Icon(Icons.share_outlined,size:18),label:Text(tr('Share station','Dela station','Podijeli stanicu'))),
          TextButton.icon(onPressed:()=>streamInfo(s),icon:const Icon(Icons.info_outline,size:18),label:Text(tr('Stream information','Ströminformation','Informacije o streamu'))),
          const SizedBox(height:24),
          Row(mainAxisAlignment:MainAxisAlignment.center,children:[
            Flexible(child:Text(song??tr('Song information unavailable','Låtinformation saknas','Podaci o pjesmi nisu dostupni'),textAlign:TextAlign.center,style:TextStyle(fontSize:20,color:song==null?muted:cyan,fontWeight:FontWeight.w600))),
            if(song!=null)_favoriteSongButton(song,s.name),
          ]),
          const SizedBox(height:28),
          StreamBuilder<PlaybackState>(stream:radio.playbackState,initialData:radio.playbackState.value,builder:(context,state){
            final playing=state.data?.playing??false;
            final processing=state.data?.processingState;
            return Column(children:[
              if(processing==AudioProcessingState.loading||processing==AudioProcessingState.buffering)...[const LinearProgressIndicator(),const SizedBox(height:8),Text(tr('Connecting…','Ansluter…','Povezivanje…'))],
              if(processing==AudioProcessingState.error)Text(tr('Stream unavailable','Strömmen är otillgänglig','Stream nije dostupan')),
              Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                IconButton(onPressed:radio.skipToPrevious,icon:const Icon(Icons.skip_previous,size:40)),
                const SizedBox(width:12),
                IconButton(onPressed:playing?radio.pause:radio.play,icon:Icon(playing?Icons.pause_circle_filled:Icons.play_circle_filled,color:cyan,size:80)),
                const SizedBox(width:12),IconButton(onPressed:radio.skipToNext,icon:const Icon(Icons.skip_next,size:40))
              ])
            ]);
          })
        ]))));
      }))
    ))));
  }
  @override Widget build(BuildContext context){
    final list=tab==1?(selectedGroup==null?favorites:favorites.where((s)=>favoriteGroups[selectedGroup]?.contains(s.id)==true).toList()):tab==2?recent:stations;
    final theme=radioTheme;
    return Theme(data:theme,child:Scaffold(
      appBar:AppBar(backgroundColor:background,title:Row(children:[ClipRRect(borderRadius:BorderRadius.circular(8),child:Image.asset(brandLogo,width:38,height:38,fit:BoxFit.contain)),const SizedBox(width:8),const Text('Wave',style:TextStyle(fontWeight:FontWeight.w800)),Text('Drive',style:TextStyle(color:cyan,fontWeight:FontWeight.w800))]),actions:[IconButton(icon:const Icon(Icons.settings_outlined),tooltip:tr('Settings','Inställningar','Postavke'),onPressed:showSettings)]),
      body:SafeArea(child:Column(children:[
        Expanded(child:tab==3?songHistoryBody():CustomScrollView(key:ValueKey(_homeReset),slivers:[
          if(tab==0) SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(16,4,16,12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Your road. Your radio.',style:TextStyle(color:mutedStrong)),
            const SizedBox(height:18),
            TextField(controller:query,textInputAction:TextInputAction.search,onSubmitted:(_)=>search(),decoration:InputDecoration(filled:true,fillColor:panel,prefixIcon:const Icon(Icons.search),hintText:tr('Search radio stations...','Sök radiostationer...','Traži radio stanice...'),suffixIcon:IconButton(onPressed:search,icon:const Icon(Icons.arrow_forward)),border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:BorderSide.none))),
            const SizedBox(height:8),
            ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:10),
              title:Text(_countryText(country,home:_recommendations),overflow:TextOverflow.ellipsis),
              trailing:const Icon(Icons.expand_more),onTap:()async{
                final value=await _pickCountry();
                if(mounted&&value!=null&&(value!=country||_homeView))chooseCountry(value);
              }),
          ]))),
          SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(16,8,16,10),child:Text(tab==1?tr('Favorites','Favoriter','Omiljene'):tab==2?tr('Recently played','Senast spelade','Nedavno slušano'):(_recommendations&&country.isEmpty?_euTitle:_lastQuery.isEmpty&&country.isEmpty?tr('Popular stations','Populära stationer','Popularne stanice'):tr('Radio stations','Radiostationer','Radio stanice')),style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)))),
          if(tab==1)SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[Expanded(child:DropdownButton<String>(isExpanded:true,value:selectedGroup??'',items:[DropdownMenuItem(value:'',child:Text(tr('All favorites','Alla favoriter','Svi favoriti'))),for(final name in favoriteGroups.keys)DropdownMenuItem(value:name,child:Text(name,overflow:TextOverflow.ellipsis))],onChanged:(v)=>setState(()=>selectedGroup=v==null||v.isEmpty?null:v))),IconButton(onPressed:favoriteGroupsPage,icon:const Icon(Icons.create_new_folder_outlined),tooltip:tr('Manage groups','Hantera grupper','Uredi grupe'))]))),
          if(loading&&tab==0)const SliverToBoxAdapter(child:LinearProgressIndicator()),
          if(tab==0&&!loading&&error.isEmpty&&stations.isEmpty)SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(16),child:Text(tr('No stations found','Inga stationer hittades','Nema pronađenih stanica')))),
          if(error.isNotEmpty)SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(16),child:Text(error))),
          SliverList(delegate:SliverChildBuilderDelegate((context,i){final s=list[i];final liked=favorites.any((x)=>x.id==s.id);return Padding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),child:ListTile(leading:artwork(s),title:Text(s.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w600)),subtitle:Text(s.country,maxLines:1),onTap:()=>openPlayer(s),onLongPress:()=>shareStation(s),trailing:Row(mainAxisSize:MainAxisSize.min,children:[IconButton(icon:Icon(liked?Icons.favorite:Icons.favorite_border,color:liked?cyan:muted),onPressed:()async{try{await radio.setFavorite(s,!liked);}catch(_){if(mounted)_notice(tr('Could not save favorite','Kunde inte spara favorit','Favorit nije spremljen'));}}),IconButton(onPressed:()=>openPlayer(s),icon:const Icon(Icons.play_circle_outline,size:30))])));},childCount:list.length)),
          if(tab==0&&_canLoadMore)SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(12),
            child:_fetchingMore?const LinearProgressIndicator():TextButton.icon(
              onPressed:_loadMore,icon:const Icon(Icons.expand_more),
              label:Text(tr('Load more stations','Visa fler stationer','Učitaj još stanica'))))),
        ])),
        if(current!=null) Container(margin:const EdgeInsets.fromLTRB(12,4,12,8),padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:miniPanel,borderRadius:BorderRadius.circular(18)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr('NOW PLAYING','SPELAS NU','TRENUTNO SVIRA'),style:TextStyle(color:cyan,fontSize:10,letterSpacing:1.5)),
          const SizedBox(height:8),
          Row(children:[InkWell(onTap:()=>openPlayer(),child:artwork(current!,size:48)),const SizedBox(width:10),Expanded(child:InkWell(onTap:()=>openPlayer(),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(current!.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.bold)),StreamBuilder<String?>(stream:radio.nowPlaying,initialData:radio.nowPlaying.value,builder:(context,snapshot)=>Text(snapshot.data??current!.country,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)))]))),IconButton(onPressed:()=>skip(-1),icon:const Icon(Icons.skip_previous)),StreamBuilder<PlaybackState>(stream:radio.playbackState,initialData:radio.playbackState.value,builder:(context,snapshot)=>IconButton(icon:Icon(snapshot.data?.playing==true?Icons.pause_circle_filled:Icons.play_circle_filled,color:cyan,size:36),onPressed:(){if(radio.playbackState.value.playing){radio.pause();}else{radio.play();}})),IconButton(onPressed:()=>skip(1),icon:const Icon(Icons.skip_next))])
        ]))
      ])),
      bottomNavigationBar:WaveAdFooter(navigation:NavigationBar(backgroundColor:panel,indicatorColor:appearanceMode=='dark'&&accentIndex==0?const Color(0xff29475a):cyan.withValues(alpha:.22),selectedIndex:tab,onDestinationSelected:selectTab,destinations:[NavigationDestination(icon:const Icon(Icons.home_outlined),label:tr('Home','Hem','Početna')),NavigationDestination(icon:const Icon(Icons.favorite_border),label:tr('Favorites','Favoriter','Omiljene')),NavigationDestination(icon:const Icon(Icons.history),label:tr('Recent','Senaste','Nedavno')),NavigationDestination(icon:const Icon(Icons.queue_music),label:tr('Song history','Låthistorik','Povijest pjesama'))]))
    ));
  }
}
