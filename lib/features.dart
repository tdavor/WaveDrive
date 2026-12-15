part of 'main.dart';

extension WaveDriveFeatures on _RadioHomeState {
  Future<void> showWhatsNew({bool manual=false}) async {
    final prefs=await SharedPreferences.getInstance();
    if(!mounted||WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed)return;
    final seen=prefs.getString('whats_new_seen');
    if(!manual&&seen==appVersion)return;
    final releases=latestReleaseNotes();
    await showDialog<void>(context:context,builder:(ctx)=>Theme(data:radioTheme,child:AlertDialog(
      title:Text(tr("What's new","Nyheter","Što je novo")+' • '+appVersion),
      content:SizedBox(width:420,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(tr('Changes in the last three versions','Ändringar i de tre senaste versionerna','Promjene u posljednje tri verzije'),style:TextStyle(color:mutedStrong)),
        for(final release in releases)...[
          const SizedBox(height:14),
          Text('v'+release.version,style:TextStyle(color:cyan,fontSize:17,fontWeight:FontWeight.bold)),
          const SizedBox(height:8),
          for(final change in release.changes)Padding(padding:const EdgeInsets.only(bottom:8),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(Icons.check_circle_outline,color:cyan,size:18),const SizedBox(width:8),Expanded(child:Text(change.localized(lang)))])),
          if(release!=releases.last)const Divider(),
        ],
        if(releaseHistory.length>releases.length)
          ExpansionTile(
            tilePadding:EdgeInsets.zero,
            title:Text(tr('Earlier changes','Tidigare ändringar','Ranije promjene')),
            children:[for(final release in releaseHistory.skip(3))...[
              Align(alignment:Alignment.centerLeft,child:Text('v'+release.version,style:TextStyle(color:cyan,fontWeight:FontWeight.bold))),
              for(final change in release.changes)ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(change.localized(lang))),
            ]],
          ),
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(tr('OK','OK','U redu')))],
    )));
    await prefs.setString('whats_new_seen',appVersion);
  }

  Future<void> radioAlarmPage() async {
    const channel=MethodChannel('wavedrive/update');
    Map<String,dynamic> saved={};
    try{saved=await channel.invokeMapMethod<String,dynamic>('alarmRead')??{};}catch(_){}
    if(!mounted)return;
    final pool=<String,Station>{for(final s in [...favorites,...recent,...stations,if(current!=null)current!])s.id:s};
    final raw=saved['station'];
    String? selected;
    if(raw is String){
      try{final s=Station.fromJson(Map<String,dynamic>.from(jsonDecode(raw)));pool[s.id]=s;selected=s.id;}catch(_){}
    }
    selected??=current?.id??(pool.isEmpty?null:pool.keys.first);
    var enabled=saved['enabled']==true;
    var time=TimeOfDay(hour:saved['hour'] as int? ??7,minute:saved['minute'] as int? ??0);
    var days=saved['days'] as int? ??127;
    var busy=false;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(route)=>Theme(data:radioTheme,child:StatefulBuilder(builder:(ctx,refresh)=>Scaffold(
      appBar:AppBar(title:Text(tr('Radio alarm','Radioalarm','Radio alarm'))),
        bottomNavigationBar:const WaveAdFooter(),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        SwitchListTile(title:Text(tr('Enable radio alarm','Aktivera radioalarm','Uključi radio alarm')),value:enabled,onChanged:(v)=>refresh(()=>enabled=v)),
        ListTile(leading:const Icon(Icons.alarm),title:Text(time.format(ctx)),onTap:()async{final t=await showTimePicker(context:ctx,initialTime:time);if(t!=null&&ctx.mounted)refresh(()=>time=t);}),
        Text(tr('Repeat on','Upprepa på','Ponavljaj')),
        Wrap(spacing:6,children:[for(var i=0;i<7;i++)FilterChip(label:Text([tr('Mon','Mån','Pon'),tr('Tue','Tis','Uto'),tr('Wed','Ons','Sri'),tr('Thu','Tor','Čet'),tr('Fri','Fre','Pet'),tr('Sat','Lör','Sub'),tr('Sun','Sön','Ned')][i]),selected:(days&(1<<i))!=0,onSelected:(v)=>refresh(()=>days=v?days|(1<<i):days&~(1<<i)))]),
        const SizedBox(height:12),
        DropdownButtonFormField<String>(initialValue:selected,decoration:InputDecoration(labelText:tr('Radio station','Radiostation','Radio stanica')),isExpanded:true,items:pool.values.map((s)=>DropdownMenuItem(value:s.id,child:Text(s.name,overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>refresh(()=>selected=v)),
        const SizedBox(height:16),
        Text(tr('Uses your system alarm volume, including in Silent and Vibrate modes. Do Not Disturb must allow alarms. Requires internet and alarm permission where applicable. It cannot ring if the phone is off or the app is force-stopped.','Använder systemets alarmvolym, även i tyst läge och vibrationsläge. Stör ej måste tillåta alarm. Internet och eventuell alarmbehörighet krävs. Alarmet fungerar inte när telefonen är avstängd eller appen tvångsstoppats.','Koristi sistemsku glasnoću alarma, čak i u tihom načinu rada i načinu vibracije. Ne ometaj mora dopuštati alarme. Potrebni su internet i, gdje je primjenjivo, dopuštenje za alarm. Ne radi dok je telefon isključen ili je aplikacija prisilno zaustavljena.')),
        const SizedBox(height:16),
        FilledButton(onPressed:busy?null:()async{
          if(enabled&&(selected==null||days==0)){ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Choose a station and at least one day','Välj station och minst en dag','Odaberi stanicu i barem jedan dan'))));return;}
          refresh(()=>busy=true);
          try{
            final state=await channel.invokeMapMethod<String,dynamic>('alarmRead')??{};
            if(enabled&&state['allowed']!=true){
              await channel.invokeMethod('alarmPermission');
              if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Allow alarms, then return and tap Save','Tillåt alarm, återvänd och tryck Spara','Dopusti alarme, vrati se i pritisni Spremi'))));
              return;
            }
            final station=selected==null?null:jsonEncode(pool[selected]!.toJson());
            final ok=await channel.invokeMethod<bool>('alarmSave',{'enabled':enabled,'hour':time.hour,'minute':time.minute,'days':days==0?127:days,'station':station});
            if(ctx.mounted){
              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(ok==true?tr('Alarm saved','Alarm sparat','Alarm spremljen'):tr('Alarm not saved','Alarmet sparades inte','Alarm nije spremljen'))));
              if(ok==true)Navigator.pop(ctx);
            }
          }catch(_){if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Could not save alarm','Kunde inte spara alarm','Alarm nije moguće spremiti'))));}
          finally{if(ctx.mounted)refresh(()=>busy=false);}
        },child:Text(tr('Save','Spara','Spremi'))),
      ]),
    )))));
  }

  Future<void> favoriteGroupsPage() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(route)=>Theme(data:radioTheme,child:StatefulBuilder(builder:(ctx,refresh){
      Future<void> persist() async {
        final prefs=await SharedPreferences.getInstance();
        await prefs.setString('favorite_groups',jsonEncode(favoriteGroups));
        radio.refreshChildren('favorites');
        for(final name in favoriteGroups.keys)radio.refreshChildren('favgroup:'+name);
        if(mounted)refreshHome((){});
        if(ctx.mounted)refresh((){});
      }
      Future<void> edit([String? old]) async {
        var name=old??'';
        final ids=<String>{...?favoriteGroups[old]};
        final result=await showDialog<bool>(context:ctx,builder:(dialog)=>StatefulBuilder(builder:(d,update)=>AlertDialog(
          title:Text(old==null?tr('New group','Ny grupp','Nova grupa'):tr('Edit group','Redigera grupp','Uredi grupu')),
          content:SizedBox(width:400,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
            TextFormField(initialValue:name,onChanged:(v)=>name=v,decoration:InputDecoration(labelText:tr('Name','Namn','Naziv'))),
            for(final s in favorites)CheckboxListTile(value:ids.contains(s.id),title:Text(s.name),onChanged:(v)=>update(()=>v==true?ids.add(s.id):ids.remove(s.id))),
            if(favorites.isEmpty)Text(tr('Add stations to favorites first','Lägg till favoriter först','Prvo dodaj omiljene stanice')),
          ]))),
          actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(tr('Cancel','Avbryt','Odustani'))),FilledButton(onPressed:()=>Navigator.pop(d,true),child:Text(tr('Save','Spara','Spremi')))],
        )));
        if(result!=true||!ctx.mounted)return;
        name=name.trim();
        if(name.isEmpty||(name!=old&&favoriteGroups.containsKey(name))){
          ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text(tr('Choose a unique group name','Välj ett unikt gruppnamn','Odaberi jedinstveni naziv grupe'))));return;
        }
        if(old!=null){favoriteGroups.remove(old);radio.refreshChildren('favgroup:'+old);}
        favoriteGroups[name]=ids.toList();
        if(selectedGroup==old)selectedGroup=name;
        await persist();
      }
      return Scaffold(appBar:AppBar(title:Text(tr('Favorite groups','Favoritgrupper','Grupe favorita'))),bottomNavigationBar:const WaveAdFooter(),body:ListView(children:[
        for(final name in favoriteGroups.keys.toList())ListTile(leading:const Icon(Icons.folder),title:Text(name),subtitle:Text('${favoriteGroups[name]!.where((id)=>favorites.any((s)=>s.id==id)).length}'),onTap:()=>edit(name),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()async{
          final ok=await showDialog<bool>(context:ctx,builder:(d)=>AlertDialog(title:Text(tr('Delete group?','Ta bort grupp?','Obrisati grupu?')),content:Text(tr('Stations remain in favorites','Stationerna finns kvar bland favoriter','Stanice ostaju u favoritima')),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(tr('Cancel','Avbryt','Odustani'))),TextButton(onPressed:()=>Navigator.pop(d,true),child:Text(tr('Delete','Ta bort','Obriši')))]));
          if(ok==true){favoriteGroups.remove(name);radio.refreshChildren('favgroup:'+name);if(selectedGroup==name)selectedGroup=null;await persist();}
        })),
        ListTile(leading:const Icon(Icons.add),title:Text(tr('Create group','Skapa grupp','Kreiraj grupu')),onTap:()=>edit()),
      ]));
    }))));
  }

  Future<void> equalizerPage() async {
    if(radio.current==null){
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('Start a station first','Starta en station först','Prvo pokreni stanicu'))));return;
    }
    try{
      final parameters=await radio.equalizer.parameters.timeout(const Duration(seconds:3));
      if(parameters.bands.isEmpty)throw StateError('Equalizer unavailable');
      final prefs=await SharedPreferences.getInstance();
      if(!mounted)return;
      var enabled=radio.equalizer.enabled;
      final gains=parameters.bands.map((b)=>b.gain).toList();
      Future<void> store() async {
        await prefs.setBool('eq_enabled',enabled);
        await prefs.setStringList('eq_gains',gains.map((x)=>x.toString()).toList());
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(builder:(route)=>Theme(data:radioTheme,child:StatefulBuilder(builder:(ctx,refresh)=>Scaffold(
        appBar:AppBar(title:const Text('Equalizer')),
        bottomNavigationBar:const WaveAdFooter(),
        body:ListView(padding:const EdgeInsets.all(16),children:[
          SwitchListTile(title:Text(tr('Enable equalizer','Aktivera equalizer','Uključi equalizer')),value:enabled,onChanged:(v)async{
            try{await radio.equalizer.setEnabled(v);if(ctx.mounted)refresh(()=>enabled=v);await store();}catch(_){}
          }),
          Wrap(spacing:8,children:[for(final preset in ['Flat','Bass','Rock','Pop','Jazz','Vocal'])ActionChip(label:Text(preset=='Flat'?tr('Flat','Neutral','Neutralno'):preset=='Vocal'?tr('Vocal','Sång','Vokal'):preset),onPressed:()async{
            try{
              for(final b in parameters.bands){
                final low=b.centerFrequency<300,high=b.centerFrequency>3000;
                final gain=switch(preset){'Bass'=>low?6.0:0.0,'Rock'=>low||high?4.0:-1.0,'Pop'=>low?1.0:high?2.0:4.0,'Jazz'=>low||high?3.0:1.0,'Vocal'=>low?-2.0:high?1.0:5.0,_=>0.0};
                gains[b.index]=gain.clamp(parameters.minDecibels,parameters.maxDecibels).toDouble();
                await b.setGain(gains[b.index]);
              }
              await radio.equalizer.setEnabled(true);
              if(ctx.mounted)refresh(()=>enabled=true);
              await store();
            }catch(_){}
          })]),
          for(final b in parameters.bands)...[
            Text('${b.centerFrequency.round()} Hz · ${gains[b.index].toStringAsFixed(1)} dB'),
            Slider(min:parameters.minDecibels,max:parameters.maxDecibels,value:gains[b.index].clamp(parameters.minDecibels,parameters.maxDecibels).toDouble(),onChanged:enabled?(v)=>refresh(()=>gains[b.index]=v):null,onChangeEnd:(v)async{try{await b.setGain(v);await store();}catch(_){}}),
          ],
        ]),
      )))));
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('Equalizer unavailable on this device','Equalizer är inte tillgänglig på enheten','Equalizer nije dostupan na ovom uređaju'))));}
  }

  Future<void> drivingPage() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(ctx)=>Theme(data:radioTheme,child:Scaffold(
      appBar:AppBar(title:Text(tr('Driving mode','Körläge','Driving Mode'))),
      body:SafeArea(child:Column(children:[
        Padding(padding:const EdgeInsets.all(12),child:Text(tr('Set up while parked. Use Android Auto when driving.','Ställ in när bilen står still. Använd Android Auto under körning.','Podesi dok vozilo miruje. Tijekom vožnje koristi Android Auto.'),textAlign:TextAlign.center)),
        StreamBuilder<MediaItem?>(stream:radio.mediaItem,initialData:radio.mediaItem.value,builder:(context,snapshot){
          final m=snapshot.data;
          final s=m==null?null:radio.station(m);
          return Column(children:[
            if(s!=null)artwork(s,size:88),
            Text(s?.name??'WaveDrive',style:const TextStyle(fontSize:26,fontWeight:FontWeight.bold),textAlign:TextAlign.center),
            if(m!=null&&m.title!=s?.name)Text(m.title,textAlign:TextAlign.center),
          ]);
        }),
        StreamBuilder<PlaybackState>(stream:radio.playbackState,initialData:radio.playbackState.value,builder:(context,snapshot)=>Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
          IconButton(onPressed:radio.skipToPrevious,icon:const Icon(Icons.skip_previous,size:52)),
          IconButton(onPressed:snapshot.data?.playing==true?radio.pause:radio.play,icon:Icon(snapshot.data?.playing==true?Icons.pause_circle_filled:Icons.play_circle_filled,size:78,color:cyan)),
          IconButton(onPressed:radio.skipToNext,icon:const Icon(Icons.skip_next,size:52)),
        ])),
        const Divider(),
        Expanded(child:ListView(children:[for(final s in favorites)Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:5),child:FilledButton.tonal(onPressed:()=>radio.select(s,List.of(favorites)),style:FilledButton.styleFrom(minimumSize:const Size(0,64)),child:Row(children:[artwork(s,size:42),const SizedBox(width:12),Expanded(child:Text(s.name,style:const TextStyle(fontSize:19),overflow:TextOverflow.ellipsis))])))])),
      ])),
    ))));
  }
}
