part of 'main.dart';

extension _CountryPicker on _RadioHomeState {
  String get _world => tr('All countries','Alla länder','Sve države');
  String get _homeTitle => tr('Home country','Hemland','Početna država');
  String get _euTitle=>tr('EU stations','EU-stationer','Stanice iz EU-a');
  String _countryText(String code,{bool home=false}) => home&&code.isEmpty ? '🇪🇺  $_euTitle' :
      '${flagFor(code)}  ${code.isEmpty ? _world : countryLabel(code,lang)}';

  Future<String?> _pickCountry({bool home=false, bool welcome=false}) async {
    final prefs = await SharedPreferences.getInstance();
    if(!mounted)return null;
    final selected = home ? _homeCountry : country;
    final suggested = welcome
        ? (WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? '').toUpperCase()
        : selected;
    final initial = CountryCatalog.cached(prefs);
    final update = CountryCatalog.refresh(prefs);
    var filter = '';
    return Navigator.of(context).push<String>(MaterialPageRoute<String>(
      fullscreenDialog:true,
      builder:(route)=>Theme(data:radioTheme,child:Scaffold(
        appBar:AppBar(title:Text(welcome
          ? tr('Choose your country','Välj ditt land','Odaberi svoju državu')
          : home ? _homeTitle : tr('Countries','Länder','Države'))),
        body:SafeArea(child:StatefulBuilder(builder:(ctx,refresh)=>Column(children:[
          if(home)Padding(padding:const EdgeInsets.fromLTRB(20,8,20,6),child:Text(tr(
            'Home will show stations from your chosen country. You can change it in Settings.',
            'På startsidan visas stationer från landet du väljer. Du kan ändra ditt val i Inställningar.',
            'Na početnoj stranici vidjet ćeš stanice iz odabrane države. Izbor možeš promijeniti u postavkama.'),
            style:TextStyle(color:mutedStrong))),
          Padding(padding:const EdgeInsets.all(16),child:TextField(
            onChanged:(v)=>refresh(()=>filter=v.trim()),
            decoration:InputDecoration(prefixIcon:const Icon(Icons.search),
              filled:true,fillColor:panel,border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:BorderSide.none),
              hintText:tr('Search countries','Sök efter land','Pretraži države')))),
          Expanded(child:FutureBuilder<List<String>>(future:update,initialData:initial,builder:(c,snapshot){
            final available = (snapshot.data ?? initial).where((code)=>!home || code!='IR');
            final pin = available.contains(suggested) ? suggested : '';
            final codes = <String>[
              if(filter.isEmpty && pin.isNotEmpty)pin,
              if(filter.isEmpty)'',
              ...sortedCountries(available,lang).where((code)=>filter.isEmpty ?
                code!=pin : countryMatches(code,filter)),
            ];
            if(codes.isEmpty)return Center(child:Text(tr('No countries found','Inga länder hittades','Nema pronađenih država')));
            return ListView.builder(key:ValueKey(filter),itemCount:codes.length,
              keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
              itemBuilder:(context,index){
                final code=codes[index];
                final highlighted=code.isNotEmpty && code==pin && filter.isEmpty;
                return ListTile(
                  leading:Text(home&&code.isEmpty?'🇪🇺':flagFor(code),style:const TextStyle(fontSize:26)),
                  title:Text(code.isEmpty?(home?_euTitle:_world):countryLabel(code,lang)),
                  subtitle:welcome&&highlighted ? Text(tr('Suggested by your phone','Föreslaget av telefonen','Prijedlog telefona')) : null,
                  trailing:!welcome && code==selected ? Icon(Icons.check_circle,color:cyan) : null,
                  tileColor:highlighted ? cyan.withValues(alpha:.09) : null,
                  onTap:()=>Navigator.pop(route,code));
              });
          })),
        ]))),
      ))));
  }

  Future<void> _changeHome({bool welcome=false}) async {
    final selected = await _pickCountry(home:true,welcome:welcome);
    if(!mounted || selected==null)return;
    try{
      final prefs=await SharedPreferences.getInstance();
      if(!await prefs.setString(homeCountryKey,selected))throw StateError('Not saved');
      radio.homeChanged();
    }catch(_){
      if(mounted)_notice(tr('Could not save your country','Kunde inte spara landet','Država nije spremljena'));
    }
    if(!mounted)return;
    refreshHome((){
      _homeView=true;
      _homeCountry=selected;
      country=selected;
      query.clear();
      stations=[];
      _homeReset++;
    });
    if(!welcome)await search();
  }
}
