part of 'main.dart';

typedef _Rule = Map<String,dynamic>;

extension RadioAutomation on _RadioHomeState {
  String get scheduleTitle=>tr('Scheduled radio','Radioschema','Raspored slušanja');
  String get _stopLabel=>tr('Stop playback','Stoppa uppspelning','Zaustavi reprodukciju');
  String get _resumeLabel=>tr('Last station in this car','Senaste stationen i bilen','Posljednja stanica u ovom autu');
  String get _saveError=>tr('Could not save settings','Kunde inte spara inställningarna','Spremanje nije uspjelo');
  List<String> get _week=>[
    tr('Mon','Mån','Pon'),tr('Tue','Tis','Uto'),tr('Wed','Ons','Sri'),
    tr('Thu','Tor','Čet'),tr('Fri','Fre','Pet'),tr('Sat','Lör','Sub'),tr('Sun','Sön','Ned')];

  Map<String,Station> _choices(String? saved){
    final previous=Station.decodeOne(saved);
    return {for(final s in [if(previous!=null)previous,...favorites,...recent,...stations,
      if(current!=null)current!,...customStations])s.id:s};
  }

  Widget _picker(Map<String,Station> pool,String? selected,String fallback,ValueChanged<String?> change){
    return DropdownButton<String>(
      value:selected??'',isExpanded:true,
      items:[
        DropdownMenuItem(value:'',child:Text(fallback,overflow:TextOverflow.ellipsis)),
        for(final s in pool.values)DropdownMenuItem(value:s.id,child:Text(s.name,overflow:TextOverflow.ellipsis)),
      ],onChanged:(v)=>change(v==''?null:v));
  }

  Future<void> bluetoothPage() async {
    const channel=_RadioHomeState._batteryChannel;
    _Rule state;
    try{state=await channel.invokeMapMethod<String,dynamic>('bluetoothRead')??{};}
    catch(_){_notice(_saveError);return;}
    if(!mounted)return;
    await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>Theme(data:radioTheme,
      child:StatefulBuilder(builder:(ctx,refresh){
        final profiles=jsonDecode(state['profiles'] as String? ?? '{}') as _Rule;
        final paired={for(final d in state['devices'] as List)d['address'] as String:d['name'] as String};
        final addresses={...profiles.keys,...paired.keys};
        final allowed=state['allowed']==true;
        Future<void> reload({bool request=false})async{
          try{
            if(request)await channel.invokeMethod<bool>('bluetoothPermission');
            final next=await channel.invokeMapMethod<String,dynamic>('bluetoothRead');
            if(ctx.mounted && next!=null)refresh(()=>state=next);
          }catch(_){_notice(_saveError);}
        }
        Future<void> edit(String address)async{
          final old=profiles[address] as _Rule?;
          final raw=old?['station'] as String?;
          final pool=_choices(raw);
          String? station=Station.decodeOne(raw)?.id;
          var enabled=old!=null, stop=old?['stop'] as bool? ?? true;
          final available=allowed && paired.containsKey(address);
          final ok=await showDialog<bool>(context:ctx,builder:(d)=>StatefulBuilder(builder:(c,set){
            return AlertDialog(title:Text(paired[address]??address),scrollable:true,
              content:SizedBox(width:420,child:Column(mainAxisSize:MainAxisSize.min,children:[
                SwitchListTile(contentPadding:EdgeInsets.zero,value:enabled,
                  title:Text(tr('Play on connection','Spela vid anslutning','Pokreni pri povezivanju')),
                  onChanged:available||enabled?(v)=>set(()=>enabled=v):null),
                if(enabled)...[
                  _picker(pool,station,_resumeLabel,(v)=>set(()=>station=v)),
                  SwitchListTile(contentPadding:EdgeInsets.zero,value:stop,
                    title:Text(tr('Stop on disconnect','Stoppa vid frånkoppling','Zaustavi pri odspajanju')),
                    onChanged:(v)=>set(()=>stop=v)),
                ],
              ])),actions:[
                TextButton(onPressed:()=>Navigator.pop(d),child:Text(tr('Cancel','Avbryt','Odustani'))),
                FilledButton(onPressed:enabled&&!available?null:()=>Navigator.pop(d,true),
                  child:Text(tr('Save','Spara','Spremi'))),
              ]);
          }));
          if(ok!=true||!ctx.mounted)return;
          try{
            final saved=await channel.invokeMethod<bool>('bluetoothSave',{
              'address':address,'enabled':enabled,'stop':stop,
              'station':station==null?null:jsonEncode(pool[station]!.toJson())});
            if(saved==true){await reload();return;}
          }catch(_){}
          _notice(_saveError);
        }
        return Scaffold(bottomNavigationBar:const WaveAdFooter(),
          appBar:AppBar(title:const Text('Smart Car Mode'),actions:[
            IconButton(onPressed:()=>reload(),icon:const Icon(Icons.refresh))]),
          body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
            Text(tr('Choose a Bluetooth device. Changes apply on the next connection. Android may limit background playback.',
              'Välj en Bluetooth-enhet. Ändringar gäller vid nästa anslutning. Android kan begränsa bakgrundsuppspelning.',
              'Odaberi Bluetooth uređaj. Promjene vrijede od sljedećeg povezivanja. Android može ograničiti pokretanje u pozadini.')),
            if(!allowed)FilledButton(onPressed:()=>reload(request:true),
              child:Text(tr('Allow nearby devices','Tillåt enheter i närheten','Dopusti uređaje u blizini'))),
            if(allowed&&paired.isEmpty)Text(tr('Pair a car in Bluetooth settings first.',
              'Parkoppla en bil i Bluetooth-inställningarna.','Prvo upari auto u Bluetooth postavkama.')),
            for(final a in addresses)ListTile(contentPadding:EdgeInsets.zero,
              leading:Icon(Icons.directions_car,color:profiles.containsKey(a)?cyan:null),
              title:Text(paired[a]??a),
              subtitle:Text(!profiles.containsKey(a)?tr('Off','Av','Isključeno'):
                Station.decodeOne(profiles[a]['station'] as String?)?.name??_resumeLabel),
              trailing:const Icon(Icons.chevron_right),onTap:()=>edit(a)),
          ])));
      }))));
  }

  Future<void> schedulePage()async{
    const channel=_RadioHomeState._batteryChannel;
    List<_Rule> rules;
    try{
      final raw=await channel.invokeMethod<String>('scheduleRead');
      rules=(jsonDecode(raw??'[]') as List).cast<_Rule>().toList();
    }catch(_){_notice(_saveError);return;}
    if(!mounted)return;
    TimeOfDay clock(int m)=>TimeOfDay(hour:m~/60,minute:m%60);
    final week=_week;
    var busy=false;
    await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>Theme(data:radioTheme,
      child:StatefulBuilder(builder:(ctx,refresh){
        Future<bool> save(List<_Rule> next,BuildContext owner)async{
          if(busy)return false;
          busy=true;
          void error(String message){
            if(owner.mounted)ScaffoldMessenger.of(owner).showSnackBar(SnackBar(content:Text(message)));
          }
          try{
            final used=<int,int>{};
            for(final rule in next.where((e)=>e['enabled']==true)){
              final m=rule['minute'] as int, days=rule['days'] as int;
              if(((used[m]??0)&days)!=0){
                error(tr('This time is already used on a selected day.',
                  'Tiden används redan en vald dag.','Termin je već zauzet na jedan od odabranih dana.'));
                return false;
              }
              used[m]=(used[m]??0)|days;
            }
            if(used.isNotEmpty){
              final info=await channel.invokeMapMethod<String,dynamic>('alarmRead');
              if(info?['allowed']!=true){
                error(tr('Allow alarms, then return and save again.','Tillåt alarm, gå tillbaka och spara igen.',
                  'Dopusti alarme, vrati se i ponovno spremi.'));
                await channel.invokeMethod('alarmPermission');
                return false;
              }
            }
            next.sort((a,b)=>(a['minute'] as int).compareTo(b['minute'] as int));
            if(await channel.invokeMethod<bool>('scheduleSave',jsonEncode(next))==true){
              if(ctx.mounted)refresh(()=>rules=next);
              return true;
            }
          }catch(_){}finally{busy=false;}
          error(_saveError);
          return false;
        }
        Future<void> edit([_Rule? old])async{
          var time=clock(old?['minute'] as int? ?? 420);
          var days=old?['days'] as int? ?? 127;
          final raw=old?['station'] as String?;
          final pool=_choices(raw);
          String? station=old==null?pool.keys.firstOrNull:Station.decodeOne(raw)?.id;
          await Navigator.push(ctx,MaterialPageRoute<void>(builder:(_)=>Theme(data:radioTheme,
            child:StatefulBuilder(builder:(c,set)=>Scaffold(
              appBar:AppBar(title:Text(scheduleTitle)),
              body:SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[
                ListTile(leading:Icon(Icons.schedule,color:cyan),title:Text(time.format(c),
                  style:Theme.of(c).textTheme.headlineMedium),onTap:()async{
                    final t=await showTimePicker(context:c,initialTime:time);
                    if(t!=null&&c.mounted)set(()=>time=t);
                  }),
                Wrap(spacing:6,children:[for(var i=0;i<7;i++)FilterChip(
                  label:Text(week[i]),selected:(days&(1<<i))!=0,
                  onSelected:(_)=>set(()=>days^=1<<i))]),
                const SizedBox(height:18),
                _picker(pool,station,_stopLabel,(v)=>set(()=>station=v)),
                if(pool.isEmpty)Text(tr('Play a station first to schedule music.',
                  'Spela en station först för att schemalägga musik.','Za zakazivanje glazbe prvo pokreni stanicu.')),
                const SizedBox(height:20),
                FilledButton(onPressed:days==0?null:()async{
                  final next=[...rules]..remove(old);
                  next.add({'minute':time.hour*60+time.minute,'days':days,
                    'enabled':old?['enabled']??true,'station':station==null?null:jsonEncode(pool[station]!.toJson())});
                  if(await save(next,c)&&c.mounted)Navigator.pop(c);
                },child:Text(tr('Save','Spara','Spremi'))),
                if(old!=null)TextButton.icon(icon:const Icon(Icons.delete_outline),
                  label:Text(tr('Delete','Ta bort','Izbriši')),onPressed:()async{
                    if(await save([...rules]..remove(old),c)&&c.mounted)Navigator.pop(c);
                  }),
              ])))))));
        }
        return Scaffold(appBar:AppBar(title:Text(scheduleTitle)),bottomNavigationBar:const WaveAdFooter(),
          body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
            Text(tr('Weekly playback at media volume. Stop events stop any station. Android may delay playback. The radio alarm has priority.',
              'Veckoschema med medievolym. Stopp gäller alla stationer. Android kan fördröja uppspelningen. Radioalarm har företräde.',
              'Tjedni raspored koristi glasnoću medija. Zaustavljanje vrijedi za svaku stanicu. Android može odgoditi reprodukciju. Budilica ima prednost.')),
            const SizedBox(height:14),
            FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),
              label:Text(tr('Add event','Lägg till tid','Dodaj termin'))),
            for(final r in rules)ListTile(contentPadding:EdgeInsets.zero,
              title:Text('${clock(r['minute'] as int).format(ctx)} · ${Station.decodeOne(r['station'] as String?)?.name??_stopLabel}'),
              subtitle:Text([for(var i=0;i<7;i++)if(((r['days'] as int)&(1<<i))!=0)week[i]].join(' · ')),
              onTap:()=>edit(r),trailing:Switch(value:r['enabled']==true,onChanged:(v)=>save([
                for(final other in rules)if(other==r){...r,'enabled':v}else other],ctx))),
          ])));
      }))));
  }
}
