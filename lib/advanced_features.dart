part of 'main.dart';

extension AdvancedWaveFeatures on _RadioHomeState {
  void _notice(String message){
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));
  }
  Future<void> carPresetsPage() async {
    final available=await radio.stored('favorites');
    final ids=await radio.carPresetIds();
    if(!mounted)return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(route)=>Theme(data:radioTheme,child:StatefulBuilder(builder:(ctx,refresh){
      final selected=presetStations(ids,available);
      final remaining=available.where((s)=>!ids.contains(s.id)).toList();
      Future<void> persist()async{
        try{await radio.saveCarPresets(List.of(ids));}
        catch(_){if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Could not save presets','Kunde inte spara bilfavoriter','Auto stanice nisu spremljene'))));}
      }
      return Scaffold(bottomNavigationBar:const WaveAdFooter(),appBar:AppBar(title:Text(tr('Car presets','Bilfavoriter','Auto stanice'))),body:SafeArea(child:Column(children:[
        Padding(padding:const EdgeInsets.all(16),child:Text(tr('Choose up to 10 favorite stations. Drag to arrange the order used in your car.','Välj upp till 10 favoriter. Dra för att ändra ordningen i bilen.','Odaberi do 10 omiljenih stanica. Povuci ih za promjenu redoslijeda u autu.'))),
        Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[Expanded(child:Text('${ids.length} / $carPresetLimit')),if(ids.isEmpty)Text(tr('No presets yet','Inga bilfavoriter ännu','Nema auto stanica'))])),
        Expanded(child:ReorderableListView.builder(
          itemCount:selected.length,
          onReorder:(oldIndex,newIndex){refresh((){if(newIndex>oldIndex)newIndex--;final id=ids.removeAt(oldIndex);ids.insert(newIndex,id);});unawaited(persist());},
          itemBuilder:(_,i){final s=selected[i];return ListTile(key:ValueKey(s.id),leading:artwork(s,size:40),title:Text(s.name),trailing:IconButton(icon:const Icon(Icons.remove_circle_outline),onPressed:(){refresh(()=>ids.remove(s.id));unawaited(persist());}));}
        )),
        const Divider(),
        Padding(padding:const EdgeInsets.all(8),child:Text(tr('Add from favorites','Lägg till från favoriter','Dodaj iz favorita'))),
        Expanded(child:ListView.builder(itemCount:remaining.length,itemBuilder:(_,i){final s=remaining[i];return ListTile(leading:artwork(s,size:40),title:Text(s.name),trailing:IconButton(icon:const Icon(Icons.add_circle_outline),onPressed:ids.length>=carPresetLimit?null:(){refresh(()=>ids.add(s.id));unawaited(persist());}));})),
      ])));
    }))));
  }

  Future<void> _externalSongSearch(String title,bool youtube) async {
    final uri=youtube?Uri.https('www.youtube.com','/results',{'search_query':title}):Uri.https('open.spotify.com','/search/$title');
    try{if(await launchUrl(uri,mode:LaunchMode.externalApplication))return;}catch(_){}
    _notice(tr('Could not open link','Kunde inte öppna länken','Poveznica se ne može otvoriti'));
  }
  Future<void> loadSongHistory() async {
    final generation=++_songHistoryRequest;
    refreshHome(()=>_songHistoryLoading=true);
    try{
      final rows=await radio.listening.records(ListeningStore.songsKey);
      if(mounted&&generation==_songHistoryRequest)refreshHome(()=>_songHistoryRows=rows);
    }finally{
      if(mounted&&generation==_songHistoryRequest)refreshHome(()=>_songHistoryLoading=false);
    }
  }

  Future<void> _toggleFavoriteSong(String title,String station,{DateTime? discoveredAt}) async {
    if(!_favoriteSongsReady||!FavoriteSong.validTitle(title,station))return;
    try{
      await _favoriteSongWrites.run(()async{
        if(!mounted)return;
        final now=DateTime.now();
        final row=FavoriteSong(title.trim(),station,discoveredAt??now,now);
        final next=FavoriteSongsStore.toggle(_favoriteSongs.value,row);
        await FavoriteSongsStore.save(await SharedPreferences.getInstance(),next);
        if(mounted)_favoriteSongs.value=next;
      });
    }catch(_){_notice(tr('Could not save song','Kunde inte spara låten','Pjesma nije spremljena'));}
  }
  Widget _favoriteSongButton(String title,String station,{DateTime? at})=>ValueListenableBuilder<List<FavoriteSong>>(
    valueListenable:_favoriteSongs,builder:(ctx,rows,_){
      final liked=rows.any((s)=>s.key==FavoriteSong.keyOf(title));
      return IconButton(
        tooltip:liked?tr('Remove favorite song','Ta bort favoritlåt','Ukloni omiljenu pjesmu'):tr('Save favorite song','Spara favoritlåt','Spremi omiljenu pjesmu'),
        icon:Icon(liked?Icons.favorite:Icons.favorite_border,color:liked?Colors.redAccent:muted),
        onPressed:!_favoriteSongsReady?null:()=>_toggleFavoriteSong(title,station,discoveredAt:at),
      );
    },
  );
  Future<void> _shareSong(String title)async{
    try{
      await const MethodChannel('wavedrive/update').invokeMethod<bool>('shareSong',{'title':title});
    }catch(_){_notice(tr('Could not share song','Kunde inte dela låten','Pjesma se ne može podijeliti'));}
  }
  Widget _songActions(String title)=>PopupMenuButton<String>(
    onSelected:(value){
      if(value=='share'){unawaited(_shareSong(title));}
      else{unawaited(_externalSongSearch(title,value=='youtube'));}
    },
    itemBuilder:(_)=>[
      PopupMenuItem(value:'youtube',child:Text(tr('Search YouTube','Sök på YouTube','Traži na YouTubeu'))),
      PopupMenuItem(value:'spotify',child:Text(tr('Search Spotify','Sök på Spotify','Traži na Spotifyju'))),
      PopupMenuItem(value:'share',child:Text(tr('Share song','Dela låt','Podijeli pjesmu'))),
    ],
  );
  String _songDate(DateTime? value){
    final at=value?.toLocal();
    return at==null?'':'${ListeningStore.dayKey(at)} ${at.hour.toString().padLeft(2,'0')}:${at.minute.toString().padLeft(2,'0')}';
  }
  Widget songHistoryBody()=>ValueListenableBuilder<List<FavoriteSong>>(
    valueListenable:_favoriteSongs,builder:(ctx,saved,_){
      final filter=_songHistoryFilter.trim().toLowerCase();
      final visible=_songHistoryRows.where((r)=>('${r['title']} ${r['station']}').toLowerCase().contains(filter)).toList();
      final liked=saved.where((r)=>('${r.title} ${r.station}').toLowerCase().contains(filter)).toList();
      liked.sort((a,b)=>_favoriteSongsSort=='title'?a.key.compareTo(b.key):_favoriteSongsSort=='oldest'?a.savedAt.compareTo(b.savedAt):b.savedAt.compareTo(a.savedAt));
      return Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(12,8,8,4),child:Row(children:[
          Expanded(child:Text(_showFavoriteSongs?tr('Favorite songs','Favoritlåtar','Omiljene pjesme'):tr('Song history','Låthistorik','Povijest pjesama'),style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold))),
          if(!_showFavoriteSongs)IconButton(icon:const Icon(Icons.delete_sweep_outlined),tooltip:tr('Clear history','Rensa historik','Obriši povijest'),onPressed:_songHistoryLoading?null:()async{
            if(!await _confirmClear(context)||!mounted)return;
            final generation=++_songHistoryRequest;
            refreshHome(()=>_songHistoryLoading=true);
            try{
              await radio.listening.clear(ListeningStore.songsKey);
              if(mounted&&generation==_songHistoryRequest)refreshHome(()=>_songHistoryRows=[]);
            }finally{
              if(mounted&&generation==_songHistoryRequest)refreshHome(()=>_songHistoryLoading=false);
            }
          }),
        ])),
        Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Row(children:[
          Expanded(child:ChoiceChip(label:Text(tr('History','Historik','Povijest')),selected:!_showFavoriteSongs,onSelected:(_)=>refreshHome(()=>_showFavoriteSongs=false))),
          const SizedBox(width:8),
          Expanded(child:ChoiceChip(avatar:const Icon(Icons.favorite,size:16),label:Text(tr('Favorite songs','Favoritlåtar','Omiljene pjesme'),overflow:TextOverflow.ellipsis),selected:_showFavoriteSongs,onSelected:(_)=>refreshHome(()=>_showFavoriteSongs=true))),
        ])),
        Padding(padding:const EdgeInsets.all(12),child:TextField(controller:_songHistoryQuery,onChanged:(value)=>refreshHome(()=>_songHistoryFilter=value),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr('Search songs or stations','Sök låtar eller stationer','Traži pjesme ili stanice')))),
        if(_showFavoriteSongs)Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[
          Expanded(child:Text('${liked.length} / ${saved.length}')),
          DropdownButton<String>(value:_favoriteSongsSort,items:[
            DropdownMenuItem(value:'newest',child:Text(tr('Newest','Nyaste','Najnovije'))),
            DropdownMenuItem(value:'oldest',child:Text(tr('Oldest','Äldsta','Najstarije'))),
            DropdownMenuItem(value:'title',child:Text(tr('Title A–Z','Titel A–Ö','Naslov A–Ž'))),
          ],onChanged:(v){if(v!=null)refreshHome(()=>_favoriteSongsSort=v);}),
        ])),
        if(!_showFavoriteSongs&&_songHistoryLoading)const LinearProgressIndicator(),
        if(_showFavoriteSongs&&liked.isEmpty)Padding(padding:const EdgeInsets.all(20),child:Text(saved.isEmpty?tr('Tap the heart next to a song to save it here.','Tryck på hjärtat bredvid en låt för att spara den här.','Dodirni srce uz pjesmu za spremanje ovdje.'):tr('No matching songs','Inga matchande låtar','Nema pronađenih pjesama'))),
        if(!_showFavoriteSongs&&!_songHistoryLoading&&visible.isEmpty)Padding(padding:const EdgeInsets.all(20),child:Text(tr('No matching recorded songs. Stations must provide track metadata.','Inga matchande sparade låtar. Stationen måste skicka låtdata.','Nema odgovarajućih pjesama. Stanica mora slati informacije o pjesmi.'))),
        Expanded(child:ListView.separated(itemCount:_showFavoriteSongs?liked.length:visible.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(_,i){
          final song=_showFavoriteSongs?liked[i]:null;
          final title=song?.title??'${visible[i]['title']}';
          final station=song?.station??'${visible[i]['station']}';
          final at=song?.discoveredAt??DateTime.tryParse('${visible[i]['at']}');
          return ListTile(leading:Icon(Icons.music_note,color:cyan),title:Text(title),subtitle:Text('$station • ${_songDate(at)}'),trailing:Row(mainAxisSize:MainAxisSize.min,children:[
            _favoriteSongButton(title,station,at:at),
            _songActions(title),
          ]));
        })),
      ]);
    },
  );

  Future<bool> _confirmClear(BuildContext ctx)async=>await showDialog<bool>(context:ctx,builder:(d)=>AlertDialog(
    title:Text(tr('Delete saved records?','Ta bort sparade uppgifter?','Obrisati spremljene podatke?')),
    content:Text(tr('This cannot be undone.','Det går inte att ångra.','Ovo se ne može poništiti.')),
    actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(tr('Cancel','Avbryt','Odustani'))),TextButton(onPressed:()=>Navigator.pop(d,true),child:Text(tr('Delete','Ta bort','Obriši')))],
  ))??false;
  String _durationLabel(int seconds){
    final h=seconds~/3600,m=(seconds%3600)~/60,s=seconds%60;
    return h>0?'${h} h ${m} min':m>0?'${m} min ${s} s':'${s} s';
  }
  Future<void> listeningStatisticsPage() async {
    var rows=await radio.listening.records(ListeningStore.statsKey);
    if(!mounted)return;
    var period='month';
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(route)=>Theme(data:radioTheme,child:StatefulBuilder(builder:(ctx,refresh){
      final now=DateTime.now(),today=ListeningStore.dayKey(DateTime.now());
      final firstDay=ListeningStore.dayKey(DateTime(now.year,now.month,1));
      final oldest=ListeningStore.dayKey(DateTime(now.year,now.month,now.day-364));
      final filtered=rows.where((r)=>period=='today'?r['day']==today:period=='month'?'${r['day']}'.compareTo(firstDay)>=0:'${r['day']}'.compareTo(oldest)>=0).toList();
      final byStation=<String,int>{},byDay=<String,int>{},byMonth=<String,int>{};
      var total=0;
      for(final r in filtered){
        final seconds=(r['seconds'] as num? ?? 0).toInt();
        final name='${r['station']}',day='${r['day']}';
        total+=seconds;byStation.update(name,(x)=>x+seconds,ifAbsent:()=>seconds);byDay.update(day,(x)=>x+seconds,ifAbsent:()=>seconds);
        if(day.length>=7)byMonth.update(day.substring(0,7),(x)=>x+seconds,ifAbsent:()=>seconds);
      }
      final ranked=byStation.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));
      final days=byDay.entries.toList()..sort((a,b)=>b.key.compareTo(a.key));
      final months=byMonth.entries.toList()..sort((a,b)=>b.key.compareTo(a.key));
      return Scaffold(bottomNavigationBar:const WaveAdFooter(),appBar:AppBar(title:Text(tr('Listening statistics','Lyssningsstatistik','Statistika slušanja')),actions:[
        IconButton(icon:const Icon(Icons.refresh),tooltip:tr('Refresh','Uppdatera','Osvježi'),onPressed:()async{final latest=await radio.listening.records(ListeningStore.statsKey);if(ctx.mounted)refresh(()=>rows=latest);}),
        IconButton(icon:const Icon(Icons.delete_sweep_outlined),tooltip:tr('Clear statistics','Rensa statistik','Obriši statistiku'),onPressed:()async{if(await _confirmClear(ctx)){await radio.listening.clear(ListeningStore.statsKey);if(ctx.mounted)refresh(()=>rows=[]);}}),
      ]),body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        DropdownButton<String>(value:period,isExpanded:true,items:[
          DropdownMenuItem(value:'today',child:Text(tr('Today','Idag','Danas'))),
          DropdownMenuItem(value:'month',child:Text(tr('This month','Denna månad','Ovaj mjesec'))),
          DropdownMenuItem(value:'all',child:Text(tr('Last 365 days','Senaste 365 dagarna','Posljednjih 365 dana'))),
        ],onChanged:(v){if(v!=null)refresh(()=>period=v);}),
        const SizedBox(height:12),Text(tr('Total listening time','Total lyssningstid','Ukupno vrijeme slušanja')),Text(_durationLabel(total),style:TextStyle(fontSize:32,fontWeight:FontWeight.bold,color:cyan)),
        const SizedBox(height:20),Text(tr('Most listened stations','Mest lyssnade stationer','Najslušanije stanice'),style:const TextStyle(fontWeight:FontWeight.bold)),
        if(ranked.isEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(tr('No listening data yet','Ingen lyssningsdata ännu','Još nema podataka o slušanju'))),
        for(final e in ranked.take(30))Padding(padding:const EdgeInsets.symmetric(vertical:7),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Expanded(child:Text(e.key)),Text(_durationLabel(e.value))]),
          const SizedBox(height:6),LinearProgressIndicator(value:total>0?e.value/total:0,color:cyan),
        ])),
        const Divider(),Text(tr('Monthly listening','Lyssning per månad','Slušanje po mjesecima'),style:const TextStyle(fontWeight:FontWeight.bold)),
        for(final e in months)ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(e.key),trailing:Text(_durationLabel(e.value))),
        const Divider(),Text(tr('Daily listening','Daglig lyssning','Slušanje po danima'),style:const TextStyle(fontWeight:FontWeight.bold)),
        for(final e in days.take(365))ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(e.key),trailing:Text(_durationLabel(e.value))),
      ])));
    }))));
  }

  bool _validStreamUrl(String raw){
    final uri=Uri.tryParse(raw.trim());
    return uri!=null&&(uri.scheme=='https'||uri.scheme=='http')&&uri.host.isNotEmpty&&uri.userInfo.isEmpty;
  }
  Future<void> _saveCustom({Station? changed,bool removed=false}) async {
    final local=jsonEncode(customStations.map((s)=>s.toJson()).toList()),groups=jsonEncode(favoriteGroups);
    await _prefsWrites.run(()async{
      final p=await SharedPreferences.getInstance();
      await p.setString('custom_stations',local);await p.setString('favorite_groups',groups);
    });
    if(changed!=null){await radio.setFavorite(changed,!removed,onlyIfPresent:!removed);await radio.updateStoredCustomStation(changed,removed:removed);}
    if(mounted)await search();
  }
  Future<void> customStationsPage() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(route)=>Theme(data:radioTheme,child:StatefulBuilder(builder:(ctx,refresh){
      return Scaffold(bottomNavigationBar:const WaveAdFooter(),appBar:AppBar(title:Text(tr('Custom stations','Egna stationer','Vlastite stanice'))),floatingActionButton:FloatingActionButton.extended(
        icon:const Icon(Icons.add),label:Text(tr('Add station','Lägg till station','Dodaj stanicu')),
        onPressed:()async{
          final station=await _customStationDialog(ctx);
          if(station==null||!mounted)return;
          refreshHome(()=>customStations.add(station));
          await radio.setFavorite(station,true);
          if(ctx.mounted)refresh((){});
          await _saveCustom();
        },
      ),body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(12,12,12,92),children:[
        Padding(padding:const EdgeInsets.all(8),child:Text(tr('Add your own HTTP or HTTPS radio stream. New stations are also added to Favorites.','Lägg till en egen radioström via HTTP eller HTTPS. Nya stationer läggs också till i Favoriter.','Dodaj vlastiti HTTP ili HTTPS radio stream. Nove stanice dodaju se i u favorite.'))),
        for(final s in customStations)ListTile(leading:artwork(s),title:Text(s.name),subtitle:Text(s.url,maxLines:1,overflow:TextOverflow.ellipsis),onTap:()=>openPlayer(s),trailing:PopupMenuButton<String>(
          itemBuilder:(_)=>[PopupMenuItem(value:'edit',child:Text(tr('Edit','Redigera','Uredi'))),PopupMenuItem(value:'delete',child:Text(tr('Delete','Ta bort','Obriši')))],
          onSelected:(v)async{
            if(v=='delete'){
              if(!await _confirmClear(ctx)||!mounted)return;
              refreshHome((){customStations.removeWhere((x)=>x.id==s.id);recent.removeWhere((x)=>x.id==s.id);for(final ids in favoriteGroups.values){ids.remove(s.id);}});
              if(ctx.mounted)refresh((){});
              await _saveCustom(changed:s,removed:true);
            }else{
              final updated=await _customStationDialog(ctx,s);
              if(updated==null||!mounted)return;
              refreshHome((){
                final i=customStations.indexWhere((x)=>x.id==s.id);if(i>=0)customStations[i]=updated;
                final j=favorites.indexWhere((x)=>x.id==s.id);if(j>=0)favorites[j]=updated;
                final k=recent.indexWhere((x)=>x.id==s.id);if(k>=0)recent[k]=updated;
              });
              if(ctx.mounted)refresh((){});
              await _saveCustom(changed:updated);
            }
          }
        )),
      ])));
    }))));
  }
  Future<Station?> _customStationDialog(BuildContext ctx,[Station? existing])async{
    final name=TextEditingController(text:existing?.name),url=TextEditingController(text:existing?.url),logo=TextEditingController(text:existing?.logo),countryField=TextEditingController(text:existing?.country);
    String? error;
    final result=await showDialog<Station>(context:ctx,builder:(d)=>StatefulBuilder(builder:(d,refresh)=>AlertDialog(
      title:Text(existing==null?tr('Add station','Lägg till station','Dodaj stanicu'):tr('Edit station','Redigera station','Uredi stanicu')),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:InputDecoration(labelText:tr('Name','Namn','Naziv'))),
        TextField(controller:url,keyboardType:TextInputType.url,decoration:InputDecoration(labelText:tr('Stream URL','Strömmens URL','URL streama'))),
        TextField(controller:logo,keyboardType:TextInputType.url,decoration:InputDecoration(labelText:tr('Logo URL (optional)','Logotypens URL (valfri)','URL logotipa (neobavezno)'))),
        TextField(controller:countryField,decoration:InputDecoration(labelText:tr('Country (optional)','Land (valfritt)','Država (neobavezno)'))),
        if(error!=null)Padding(padding:const EdgeInsets.only(top:10),child:Text(error!,style:TextStyle(color:Theme.of(d).colorScheme.error))),
      ])),actions:[
        TextButton(onPressed:()=>Navigator.pop(d),child:Text(tr('Cancel','Avbryt','Odustani'))),
        FilledButton(onPressed:(){
          if(name.text.trim().isEmpty||!_validStreamUrl(url.text)||(logo.text.trim().isNotEmpty&&!_validStreamUrl(logo.text))){
            refresh(()=>error=tr('Enter a name and a valid HTTP(S) URL.','Ange namn och en giltig HTTP(S)-URL.','Unesi naziv i ispravan HTTP(S) URL.'));return;
          }
          if(customStations.any((s)=>s.id!=existing?.id&&s.url==url.text.trim())){
            refresh(()=>error=tr('This stream already exists.','Strömmen finns redan.','Ovaj stream već postoji.'));return;
          }
          Navigator.pop(d,Station(existing?.id??'custom:${DateTime.now().microsecondsSinceEpoch}',name.text.trim(),url.text.trim(),countryField.text.trim(),logo.text.trim()));
        },child:Text(tr('Save','Spara','Spremi'))),
      ],
    )));
    // Wait for the dialog's closing animation before disposing its controllers.
    Future.delayed(const Duration(milliseconds:350),(){name.dispose();url.dispose();logo.dispose();countryField.dispose();});
    return result;
  }

  Future<void> smartStreamSettings()async{
    final prefs=await SharedPreferences.getInstance();
    if(!mounted)return;
    var enabled=prefs.getBool('smart_stream')??true;
    var save=prefs.getBool('save_mobile')??false;
    var busy=false;
    await showDialog<void>(context:context,builder:(dialog)=>Theme(data:radioTheme,child:StatefulBuilder(builder:(ctx,refresh){
      Future<void> change(bool master,bool value)async{
        refresh(()=>busy=true);
        try{
          if(!await prefs.setBool(master?'smart_stream':'save_mobile',value))throw StateError('save');
          if(master){enabled=value;}else{save=value;}
        }catch(_){_notice(tr('Could not save','Kunde inte spara','Spremanje nije uspjelo'));}
        finally{if(ctx.mounted)refresh(()=>busy=false);}
      }
      return AlertDialog(title:const Text('Smart Stream'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        SwitchListTile(contentPadding:EdgeInsets.zero,value:enabled,onChanged:busy?null:(v)=>change(true,v),
          title:Text(tr('Automatic fallback','Automatiskt byte','Automatski prijelaz')),
          subtitle:Text(tr('Try another stream with the same station name and country after a failure.','Prova en annan ström med samma stationsnamn och land vid avbrott.','Nakon prekida pokušaj drugi stream s istim nazivom stanice i državom.'))),
        SwitchListTile(contentPadding:EdgeInsets.zero,value:save,onChanged:busy||!enabled?null:(v)=>change(false,v),
          title:Text(tr('Save mobile data','Spara mobildata','Štedi mobilne podatke')),
          subtitle:Text(tr('Prefer lower bitrates on mobile data at the next connection, when available.','Välj lägre bithastighet på mobilnät vid nästa anslutning om möjligt.','Na mobilnoj mreži pri sljedećem spajanju odaberi niži bitrate ako postoji.'))),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:Text(tr('Done','Klar','Gotovo')))]);
    })));
  }

  Future<void> shareStation(Station station)async{
    final source=radio.current?.id==station.id?radio.resolvedStream??station:station;
    final link=stationLink(source);
    if(link==null){_notice(tr('This address cannot be shared','Adressen kan inte delas','Ovu adresu nije moguće podijeliti'));return;}
    final label=tr('Share station','Dela station','Podijeli stanicu');
    if(station.id.startsWith('custom:')||Uri.parse(link).hasQuery||Uri.parse(link).hasFragment){
      final ok=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:Text(label),content:SingleChildScrollView(child:Text(tr('Check the full address for private access tokens before sharing.','Kontrollera att adressen inte innehåller privata åtkomstnycklar.','Prije dijeljenja provjeri sadrži li adresa privatne pristupne podatke.')+'\n\n'+link)),actions:[
        TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(tr('Cancel','Avbryt','Odustani'))),
        TextButton(onPressed:()=>Navigator.pop(d,true),child:Text(tr('Continue','Fortsätt','Nastavi')))]));
      if(ok!=true||!mounted)return;
    }
    await showDialog<void>(context:context,builder:(d)=>Theme(data:radioTheme,child:AlertDialog(
      title:Text(station.name,maxLines:2,overflow:TextOverflow.ellipsis),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        QrImageView(data:link,size:230,backgroundColor:Colors.white,padding:const EdgeInsets.all(16),semanticsLabel:label),
        const SizedBox(height:12),SelectableText(link,maxLines:3,style:const TextStyle(fontSize:13)),
        ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.copy),title:Text(tr('Copy link','Kopiera länk','Kopiraj poveznicu')),onTap:()async{
          await Clipboard.setData(ClipboardData(text:link));
          if(d.mounted)Navigator.pop(d);
          _notice(tr('Link copied','Länk kopierad','Poveznica kopirana'));
        }),
        FilledButton.icon(icon:const Icon(Icons.share_outlined),label:Text(label),onPressed:()async{
          try{
            final name=station.name;
            await _RadioHomeState._batteryChannel.invokeMethod<bool>('shareSong',{'title':'WaveDrive • '+(name.length>90?name.substring(0,90):name)+'\n'+link});
          }catch(_){_notice(tr('Could not share','Kunde inte dela','Dijeljenje nije uspjelo'));}
        }),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:Text(tr('Close','Stäng','Zatvori')))])));
  }

  void streamInfo(Station original){
    final station=radio.current?.id==original.id?radio.resolvedStream??original:original;
    final mb=ListeningStore.estimatedMbPerHour(station.bitrate);
    final unknown=tr('Unknown','Okänd','Nepoznato');
    showDialog<void>(context:context,builder:(d)=>Theme(data:radioTheme,child:AlertDialog(
      title:Text(tr('Stream information','Ströminformation','Informacije o streamu')),
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(station.name,style:const TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:12),
        Text('${tr('Audio format','Ljudformat','Audio format')}: ${station.codec.isEmpty?unknown:station.codec}'),
        Text('Bitrate: ${station.bitrate>0?'${station.bitrate} kbps':unknown}'),
        Text('${tr('Estimated data usage','Beräknad dataförbrukning','Procijenjena potrošnja podataka')}: ${mb==null?unknown:'${mb.toStringAsFixed(1)} MB/h'}'),
        const SizedBox(height:10),
        Text(tr('Values are reported by the radio directory, not measured in real time. Actual data usage may differ.','Värdena kommer från radiokatalogen, inte från realtidsmätning. Verklig dataförbrukning kan avvika.','Vrijednosti daje radiokatalog, nisu mjerene u stvarnom vremenu. Stvarna potrošnja može se razlikovati.'),style:TextStyle(fontSize:12,color:muted)),
      ]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:Text(tr('Close','Stäng','Zatvori')))],
    )));
  }

  Future<void> bluetoothPage() async {
    Map<String,dynamic> state={};
    try{state=await _RadioHomeState._batteryChannel.invokeMapMethod<String,dynamic>('bluetoothRead')??{};}catch(_){}
    if(!mounted)return;
    var enabled=state['enabled']==true;
    String? address=state['address'] as String?;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(route)=>Theme(data:radioTheme,child:StatefulBuilder(builder:(ctx,refresh){
      final devices=(state['devices'] as List? ?? []).map((e)=>Map<String,dynamic>.from(e as Map)).toList();
      final allowed=state['allowed']==true;
      final selected=devices.any((e)=>e['address']==address)?address:null;
      Future<void> reload()async{
        try{
          final next=await _RadioHomeState._batteryChannel.invokeMapMethod<String,dynamic>('bluetoothRead')??{};
          if(ctx.mounted)refresh(()=>state=next);
        }catch(_){}
      }
      return Scaffold(bottomNavigationBar:const WaveAdFooter(),appBar:AppBar(title:Text(tr('Bluetooth auto play','Automatisk Bluetooth-uppspelning','Bluetooth automatska reprodukcija')),actions:[IconButton(onPressed:reload,icon:const Icon(Icons.refresh))]),
        body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
          Text(tr('Automatically resume the last station when the selected paired audio device connects. Android and device restrictions may prevent background playback.','Återuppta senaste stationen när vald parkopplad ljudenhet ansluts. Android- och enhetsbegränsningar kan hindra uppspelning i bakgrunden.','Automatski pokreni posljednju stanicu kada se spoji odabrani upareni audio uređaj. Android i uređaj mogu ograničiti pokretanje u pozadini.')),
          if(!allowed)FilledButton(onPressed:()async{try{await _RadioHomeState._batteryChannel.invokeMethod<bool>('bluetoothPermission');await reload();}catch(_){}},child:Text(tr('Allow nearby devices','Tillåt enheter i närheten','Dopusti uređaje u blizini'))),
          const SizedBox(height:12),
          DropdownButton<String>(value:selected,isExpanded:true,hint:Text(tr('Choose a paired device','Välj parkopplad enhet','Odaberi upareni uređaj')),items:[for(final e in devices)DropdownMenuItem(value:e['address'] as String,child:Text('${e['name']}',overflow:TextOverflow.ellipsis))],onChanged:allowed?(v)=>refresh(()=>address=v):null),
          if(allowed&&devices.isEmpty)Text(tr('Pair a car or speaker in Android Bluetooth settings first.','Parkoppla en bil eller högtalare i Androids Bluetooth-inställningar först.','Prvo upari automobil ili zvučnik u Android Bluetooth postavkama.')),
          SwitchListTile(title:Text(tr('Auto play','Automatisk uppspelning','Automatska reprodukcija')),value:enabled,onChanged:allowed?(v)=>refresh(()=>enabled=v):null),
          const SizedBox(height:12),FilledButton(onPressed:enabled&&(!allowed||selected==null)?null:()async{
            try{
              final saved=await _RadioHomeState._batteryChannel.invokeMethod<bool>('bluetoothSave',{'enabled':enabled,'address':selected});
              if(saved==true&&ctx.mounted){Navigator.pop(ctx);return;}
            }catch(_){}
            if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Could not save Bluetooth settings','Kunde inte spara Bluetooth-inställningar','Bluetooth postavke nije moguće spremiti'))));
          },child:Text(tr('Save','Spara','Spremi'))),
        ])));
    }))));
  }

  Future<void> appearancePage() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(route)=>StatefulBuilder(builder:(ctx,refresh){
      Future<void> persist()async{
        final p=await SharedPreferences.getInstance();
        await p.setString('appearance_mode',appearanceMode);
        await p.setInt('appearance_accent',accentIndex);
      }
      final options=<String,String>{
        'dark':tr('Original dark','Original mörk','Originalna tamna'),
        'black':tr('AMOLED black','AMOLED-svart','AMOLED crna'),
        'light':tr('Light','Ljus','Svijetla'),
        'system':tr('Automatic – follow system','Automatisk – följ systemet','Automatski – prema sustavu'),
      };
      return Theme(data:radioTheme,child:Scaffold(bottomNavigationBar:const WaveAdFooter(),appBar:AppBar(title:Text(tr('Appearance','Utseende','Izgled'))),body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text(tr('Theme','Tema','Tema'),style:const TextStyle(fontWeight:FontWeight.bold)),
        RadioGroup<String>(groupValue:appearanceMode,onChanged:(v)async{if(v==null||!mounted)return;refreshHome(()=>appearanceMode=v);refresh((){});await persist();},child:Column(children:[for(final e in options.entries)RadioListTile<String>(value:e.key,title:Text(e.value))])),
        const Divider(),Text(tr('Accent color','Accentfärg','Akcentna boja'),style:const TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:12),
        Wrap(spacing:12,runSpacing:12,children:[for(var i=0;i<accentPalette.length;i++)InkWell(
          onTap:()async{if(!mounted)return;refreshHome(()=>accentIndex=i);refresh((){});await persist();},
          borderRadius:BorderRadius.circular(26),child:Container(width:48,height:48,decoration:BoxDecoration(color:accentPalette[i],shape:BoxShape.circle,border:Border.all(color:accentIndex==i?Theme.of(ctx).colorScheme.onSurface:Colors.transparent,width:3)),child:accentIndex==i?const Icon(Icons.check,color:Colors.black):null),
        )]),
        const SizedBox(height:18),FilledButton.tonal(onPressed:()async{refreshHome((){appearanceMode='dark';accentIndex=0;});refresh((){});await persist();},child:Text(tr('Restore default appearance','Återställ standardutseende','Vrati zadani izgled'))),
      ]))));
    })));
  }
}
