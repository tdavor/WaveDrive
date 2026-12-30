// Keep releases in descending order. Add each new version here.
// The dialog always displays the three most recent releases, regardless of
// which versions the user previously installed or acknowledged.
class ReleaseChange {
  final String en, sv, hr;
  const ReleaseChange(this.en,this.sv,this.hr);
  String localized(String language)=>language=='sv'?sv:language=='hr'?hr:en;
}

class ReleaseNotes {
  final String version;
  final List<ReleaseChange> changes;
  const ReleaseNotes(this.version,this.changes);
}

const releaseHistory = <ReleaseNotes>[
  ReleaseNotes('1.5.0',[
    ReleaseChange('Choose your home country on first launch or explore EU stations. Change your choice in Settings.','Välj ditt land vid första starten eller utforska stationer från EU. Du kan ändra ditt val i Inställningar.','Pri prvom pokretanju odaberi početnu državu ili istraži stanice iz EU-a. Izbor možeš promijeniti u postavkama.'),
    ReleaseChange('Browse countries worldwide with flags on your phone and in Android Auto.','Bläddra bland länder i hela världen med flaggor på mobilen och i Android Auto.','Pregledaj države iz cijelog svijeta sa zastavama na telefonu i u Android Autu.'),
    ReleaseChange('Search by country, load more stations and see fewer duplicate results.','Sök efter land, visa fler stationer och få färre dubbletter.','Pretraži države i učitaj više stanica uz automatsko uklanjanje duplikata.'),
  ]),
  ReleaseNotes('1.4.0',[
    ReleaseChange('Smart Car Mode remembers your station for each car and can stop playback on disconnect.','Smart Car Mode minns din station för varje bil och kan stoppa uppspelningen vid frånkoppling.','Smart Car Mode pamti stanicu za svaki auto i po želji zaustavlja reprodukciju pri odspajanju.'),
    ReleaseChange('Schedule stations and stop times by day of the week.','Schemalägg stationer och stopptider för olika veckodagar.','Odaberi dane i vrijeme za pokretanje, promjenu i zaustavljanje stanice.'),
  ]),
  ReleaseNotes('1.3.0',[
    ReleaseChange('Smart Stream: try backup streams and optionally save mobile data.','Smart Stream: prova reservströmmar och spara mobildata om du vill.','Smart Stream: rezervni streamovi i opcionalna štednja mobilnih podataka.'),
    ReleaseChange('Share a station from the player or long-press a station for a link and QR code.','Dela från spelaren eller håll in en station för länk och QR-kod.','Podijeli stanicu iz playera ili je dugo pritisni za poveznicu i QR kod.'),
  ]),
  ReleaseNotes('1.2.12',[
    ReleaseChange('Android Auto: dedicated launcher artwork, consistent browser capabilities before app startup, and matching station IDs between browse and playback. Added external media-browser regression checks.','Android Auto: separat startikon, konsekventa webbläsarfunktioner före appstart och matchande stations-ID vid bläddring och uppspelning. Externa mediebläddrartester.','Android Auto: zasebna ikona, dosljedna konfiguracija medijskog servisa prije pokretanja aplikacije i usklađeni ID-jevi stanica u izborniku i playeru. Dodan test vanjskog medijskog klijenta.'),
  ]),
  ReleaseNotes('1.2.11',[
    ReleaseChange('Android Auto: native four-tab browse menu, bounded media-browser reconnection and improved connection diagnostics.','Android Auto: fyra inbyggda flikar, begränsade återanslutningsförsök och bättre anslutningsdiagnostik.','Android Auto: četiri glavne kategorije, ograničeni pokušaji ponovnog spajanja medijskog servisa i bolja dijagnostika.'),
  ]),
  ReleaseNotes('1.2.10',[
    ReleaseChange('Save favorite songs from the player or song history. Search, sort, share and open Spotify or YouTube; favorites stay saved when history is cleared.','Spara favoritlåtar från spelaren eller låthistoriken. Sök, sortera, dela och öppna Spotify eller YouTube; favoriter finns kvar när historiken rensas.','Spremi omiljene pjesme iz playera ili povijesti. Pretraži, sortiraj, dijeli i otvori Spotify ili YouTube; favoriti ostaju spremljeni nakon brisanja povijesti.'),
  ]),
  ReleaseNotes('1.2.9',[
    ReleaseChange('Visible update download progress, Android installation confirmation, error details and manual download fallback.','Synliga nedladdningsförlopp, Androids installationsbekräftelse, felinformation och manuell nedladdning som reserv.','Vidljiv napredak preuzimanja, Android potvrda instalacije, detalji grešaka i mogućnost ručnog preuzimanja.'),
  ]),
  ReleaseNotes('1.2.8',[
    ReleaseChange('Small optional banner ads in the phone footer, with privacy choices in Settings. No ads in Android Auto or Driving Mode.','Små valfria bannerannonser längst ned i telefonappen, med integritetsval i inställningarna. Inga annonser i Android Auto eller körläge.','Mali opcionalni oglasi u podnožju telefonskih ekrana, s postavkama privatnosti. Bez oglasa na Android Autu i u načinu vožnje.'),
  ]),
  ReleaseNotes('1.2.7',[
    ReleaseChange('Improved Android Auto cold-start discovery: the native media browser responds without waiting for Flutter startup, and the shared audio engine starts when needed.','Förbättrad upptäckt vid kallstart i Android Auto: medietjänsten svarar utan att vänta på Flutter och den gemensamma ljudmotorn startas vid behov.','Poboljšano otkrivanje pri hladnom pokretanju Android Auta: medijski servis odgovara bez čekanja na Flutter, a zajednički audio engine pokreće se prema potrebi.'),
  ]),
  ReleaseNotes('1.2.6',[
    ReleaseChange('Radio alarms use the Android alarm volume in Silent and Vibrate modes. Normal radio playback uses media volume. Do Not Disturb still respects system alarm permissions.','Radioalarm använder Androids alarmvolym i tyst läge och vibrationsläge. Vanlig radio använder medievolym. Stör ej följer systemets inställningar för alarm.','Radio alarm koristi Androidovu glasnoću alarma u tihom načinu rada i načinu vibracije. Obični radio koristi glasnoću medija. Način Ne ometaj poštuje sistemske postavke alarma.'),
  ]),
  ReleaseNotes('1.2.5',[
    ReleaseChange('Android Auto cold-start improvements: initialize the shared engine and media service without waiting for artwork writes.','Förbättrad kallstart i Android Auto: medietjänsten startar utan att vänta på bildskrivning.','Poboljšano pokretanje Android Auta bez čekanja na zapisivanje slika.'),
    ReleaseChange('Car presets: choose and arrange up to ten favorite stations for the car.','Bilfavoriter: välj och ordna upp till tio favoritstationer för bilen.','Auto stanice: odaberi i poredaj do deset omiljenih stanica za automobil.'),
    ReleaseChange('Add or remove favorites from supported Android Auto playback controls, synchronized with the phone.','Lägg till eller ta bort favoriter via uppspelningskontroller i Android Auto som stöder detta, synkroniserat med telefonen.','Dodaj ili ukloni favorite preko podržanih kontrola u Android Autu, sinkronizirano s mobitelom.'),
    ReleaseChange('Station queues follow the selected browse folder and support queue selection and steering-wheel skip.','Stationskön följer vald mapp och stöder val i kön och rattknappar.','Redoslijed stanica prati odabranu grupu, uz odabir iz reda i tipke na volanu.'),
    ReleaseChange('Network-aware live reconnect with offline waiting and slower retries during extended outages.','Nätverksmedveten återanslutning till live med väntan offline och glesare försök vid längre avbrott.','Ponovno spajanje na LIVE prema stanju mreže, uz čekanje bez veze i rjeđe pokušaje tijekom dužih prekida.'),
    ReleaseChange('Sharper station artwork, prioritized playing-station images and clearer artist, track and station metadata when supplied.','Skarpare stationsbilder, prioriterad bild för aktuell station och tydligare artist-, låt- och stationsinformation när den finns.','Oštriji logotipi, prioritet logotipa aktualne stanice i jasniji podaci o izvođaču, pjesmi i stanici kada su dostupni.'),
  ]),
  ReleaseNotes('1.2.4',[
    ReleaseChange('Smart Live Resume: after a pause or temporary audio-focus interruption, the radio reconnects to the current live stream instead of replaying old buffered audio.','Smart Live Resume: efter paus eller tillfälligt avbrott i ljudfokus ansluter radion på nytt till den aktuella liveströmmen i stället för att spela gammalt buffrat ljud.','Smart Live Resume: nakon pauze ili privremenog gubitka audio fokusa radio se ponovno spaja na aktualni prijenos uživo umjesto reprodukcije starog buffera.'),
    ReleaseChange('Automatic resume is cancelled by manual stop or pause; short duckable navigation prompts do not reconnect the stream.','Automatisk återupptagning avbryts vid manuellt stopp eller paus; korta navigeringsmeddelanden med sänkt volym kräver ingen ny anslutning.','Ručno zaustavljanje ili pauza poništava automatski nastavak; kratke navigacijske upute koje samo stišavaju zvuk ne uspostavljaju novu vezu.'),
  ]),
  ReleaseNotes('1.2.3',[
    ReleaseChange('Tapping Home now clears the station search and country filter, returns to the top and reloads Popular stations without interrupting playback.','Ett tryck på Hem rensar stationssökningen och landsfiltret, återgår till toppen och visar Populära stationer utan att avbryta uppspelningen.','Pritisak na Početnu briše pretragu i odabir države, vraća prikaz na vrh i učitava Popularne stanice bez prekida reprodukcije.'),
    ReleaseChange('Removed in-app voice search and app-specific voice control for now. Text search and standard Android Auto playback controls remain available.','Röstsökning i appen och appspecifik röststyrning har tagits bort tills vidare. Textsökning och vanliga uppspelningskontroller i Android Auto finns kvar.','Glasovno pretraživanje i glasovno upravljanje specifično za aplikaciju privremeno su uklonjeni. Tekstualna pretraga i standardne kontrole reprodukcije u Android Autu ostaju dostupni.'),
  ]),
  ReleaseNotes('1.2.2',[
    ReleaseChange('Song history moved from Settings to the bottom navigation, alongside Home, Favorites and Recent.','Låthistoriken har flyttats från Inställningar till den nedre navigeringen, bredvid Hem, Favoriter och Senaste.','Povijest pjesama premještena je iz Postavki u donji izbornik, uz Početnu, Omiljene i Nedavno.'),
  ]),
  ReleaseNotes('1.2.1',[
    ReleaseChange('Stabilized player commands, station changes and reconnection; obsolete stream loads are cancelled.','Stabilare uppspelning, stationsbyten och återanslutning; inaktuella strömladdningar avbryts.','Stabilizirane naredbe playera, promjena stanica i ponovno povezivanje; zastarjela učitavanja se prekidaju.'),
    ReleaseChange('Limited artwork cache and image sizes, with retry of unavailable artwork.','Begränsad bildcache och bildstorlek, med nya försök för otillgängliga bilder.','Ograničena predmemorija i veličina slika, uz ponovne pokušaje nedostupnih slika.'),
    ReleaseChange('Safer recovery of saved stations and groups; original damaged records are retained locally for recovery.','Säkrare återställning av sparade stationer och grupper; skadade originalposter behålls lokalt för återställning.','Sigurniji oporavak spremljenih stanica i grupa; oštećeni izvorni zapisi čuvaju se lokalno za oporavak.'),
    ReleaseChange('Single native alarm configuration and accurate scheduling feedback.','En gemensam alarmkonfiguration och korrekt besked om schemaläggning.','Jedinstvene postavke alarma i točna povratna informacija o zakazivanju.'),
    ReleaseChange('Reduced statistics writes and improved song-history handling.','Färre statistikskrivningar och förbättrad låthistorik.','Rjeđe spremanje statistike i poboljšana povijest pjesama.'),
    ReleaseChange('Stable-release updates only, with file-size, checksum when supplied, version and signing checks.','Endast stabila uppdateringar, med kontroll av filstorlek, kontrollsumma när tillgänglig, version och signatur.','Samo stabilne nadogradnje uz provjeru veličine, kontrolnog zbroja kada je dostupan, verzije i potpisa.'),
    ReleaseChange('Faster startup, cached directory results, cancelled obsolete searches and refreshed custom stations in Android Auto.','Snabbare start, cachade katalogresultat, avbrutna inaktuella sökningar och uppdaterade egna stationer i Android Auto.','Brže pokretanje, predmemorirani rezultati, prekid zastarjelih pretraga i osvježene vlastite stanice u Android Autu.'),
    ReleaseChange('Single in-app update approval followed by automatic download and installation when Android permits it; Play-managed copies remain on Play updates.','Ett godkännande i appen följt av automatisk hämtning och installation när Android tillåter det; Play-versioner uppdateras via Play.','Jedno odobrenje u aplikaciji, zatim automatsko preuzimanje i instalacija kada Android to dopušta; Play izdanje nadograđuje se putem Playa.'),
    ReleaseChange('Reduced phone artwork memory cache and avoided rebuilding the full radio list on song metadata changes.','Minskad bildcache i minnet och färre ombyggnader av radiolistan när låtdata ändras.','Smanjena memorijska predmemorija slika i izbjegnuto ponovno iscrtavanje cijelog popisa pri promjeni podataka o pjesmi.'),
    ReleaseChange('Expanded automated quality checks and pinned Flutter build version.','Utökade automatiska kvalitetskontroller och fast Flutter-version för byggen.','Proširene automatske QA provjere i fiksirana verzija Fluttera za build.'),
  ]),
  ReleaseNotes('1.2.0',[
    ReleaseChange('Song history with broadcaster track information, station, time and YouTube/Spotify search.','Låthistorik med låtdata från radiostationen, station, tid och sökning på YouTube/Spotify.','Povijest pjesama s podacima stanice, nazivom stanice, vremenom i pretragom na YouTubeu/Spotifyju.'),
    ReleaseChange('Microphone button for voice search using Android speech recognition.','Mikrofonknapp för röstsökning via Androids taligenkänning.','Tipka mikrofona za glasovno pretraživanje putem Android prepoznavanja govora.'),
    ReleaseChange('Add, edit and delete custom radio streams with optional logo URL.','Lägg till, redigera och ta bort egna radioströmmar med valfri logotyp-URL.','Dodavanje, uređivanje i brisanje vlastitih radio streamova uz neobavezni URL logotipa.'),
    ReleaseChange('Local listening statistics: time, most listened stations and daily/monthly totals.','Lokal lyssningsstatistik: tid, mest lyssnade stationer och dagliga/månatliga summor.','Lokalna statistika slušanja: vrijeme, najslušanije stanice i dnevni/mjesečni zbrojevi.'),
    ReleaseChange('Optional Bluetooth auto play for a selected paired audio device, subject to Android restrictions.','Valfri automatisk Bluetooth-uppspelning för vald parkopplad ljudenhet, med Androids begränsningar.','Neobavezna automatska Bluetooth reprodukcija za odabrani upareni audio uređaj, uz Androidova ograničenja.'),
    ReleaseChange('Stream format, bitrate and estimated data use when available from the directory.','Strömformat, bithastighet och beräknad dataförbrukning när uppgifterna finns i katalogen.','Format streama, bitrate i procijenjena potrošnja podataka kada su dostupni u katalogu.'),
    ReleaseChange('Personalize the accent color and switch between original dark, AMOLED black, light and system theme.','Anpassa accentfärg och välj original mörk, AMOLED-svart, ljus eller systemtema.','Prilagodi akcentnu boju i odaberi originalnu tamnu, AMOLED crnu, svijetlu ili temu sustava.'),
  ]),
  ReleaseNotes('1.1.2',[
    ReleaseChange('What’s New now shows the three latest releases, grouped by version, even if you have already read earlier release notes.','Nyheter visar nu de tre senaste versionerna, grupperade efter version, även om du redan har läst tidigare ändringar.','Što je novo sada prikazuje tri posljednje verzije, grupirane po verzijama, čak i ako su prethodne novosti već pročitane.'),
  ]),
  ReleaseNotes('1.1.1',[
    ReleaseChange('GitHub APK updates download automatically without a separate download dialog.','GitHub-uppdateringar hämtas automatiskt utan en separat hämtningsdialog.','GitHub APK nadogradnje automatski se preuzimaju bez posebnog prozora za preuzimanje.'),
    ReleaseChange('Android PackageInstaller handles the update confirmation. Source permission and system security checks still apply.','Android PackageInstaller hanterar uppdateringsbekräftelsen. Källbehörighet och systemets säkerhetskontroller gäller fortfarande.','Android PackageInstaller upravlja potvrdom nadogradnje. Dopuštenje izvora i sigurnosne provjere sustava i dalje vrijede.'),
    ReleaseChange('Verified APK downloads can be reused; app package, version and signing certificate are checked.','Verifierade APK-filer kan återanvändas; paketnamn, version och signeringscertifikat kontrolleras.','Provjereni APK može se ponovno koristiti; provjeravaju se naziv paketa, verzija i certifikat potpisa.'),
    ReleaseChange('Google Play builds continue to use Play-managed updates.','Google Play-versioner fortsätter att uppdateras via Play.','Google Play izdanje i dalje se nadograđuje putem Playa.'),
  ]),
  ReleaseNotes('1.1.0',[
    ReleaseChange('Radio alarm: select a station, time and repeat days.','Radioalarm: välj station, tid och veckodagar.','Radio alarm: odabir stanice, vremena i dana ponavljanja.'),
    ReleaseChange('Create, edit and delete favorite groups; browse them in Android Auto.','Skapa, redigera och ta bort favoritgrupper; bläddra bland dem i Android Auto.','Kreiranje, uređivanje i brisanje grupa favorita; pregled grupa u Android Autu.'),
    ReleaseChange('Equalizer with adjustable frequency bands and Flat, Bass, Rock, Pop, Jazz and Vocal presets, on supported devices.','Equalizer med justerbara frekvensband och profilerna Neutral, Bass, Rock, Pop, Jazz och Sång på kompatibla enheter.','Equalizer s podesivim frekvencijama i profilima Flat, Bass, Rock, Pop, Jazz i Vocal na podržanim uređajima.'),
    ReleaseChange('Android home screen widget with station artwork, song information and playback controls.','Startskärmswidget med stationsbild, låtinformation och uppspelningskontroller.','Widget početnog zaslona s logom stanice, informacijama o pjesmi i kontrolama reprodukcije.'),
    ReleaseChange('Improved voice station search through the Android assistant; favorites and recent stations are searched first.','Förbättrad röstsökning via Androids assistent; favoriter och senast spelade stationer söks först.','Poboljšano glasovno traženje stanica preko Android asistenta; prvo se pretražuju favoriti i nedavno slušane stanice.'),
    ReleaseChange('Driving Mode with large controls and quick access to favorites, for use while parked.','Körläge med stora kontroller och snabb åtkomst till favoriter, för användning när bilen står still.','Driving Mode s velikim kontrolama i brzim pristupom favoritima, za korištenje dok vozilo miruje.'),
    ReleaseChange('Localized What’s New dialog after updates, also accessible from Settings.','Lokaliserad nyhetsdialog efter uppdateringar, även tillgänglig i Inställningar.','Lokalizirana obavijest Što je novo nakon nadogradnje, dostupna i u Postavkama.'),
    ReleaseChange('Privacy policy updated for local alarm, widget and favorite-group settings.','Integritetspolicyn uppdaterades för lokala alarm-, widget- och favoritgruppsinställningar.','Pravila privatnosti ažurirana za lokalne postavke alarma, widgeta i grupa favorita.'),
  ]),
  ReleaseNotes('1.0.11',[
    ReleaseChange('Native Android Auto browse menu available during cold startup.','Inbyggd Android Auto-meny tillgänglig vid kallstart.','Izvorni Android Auto izbornik dostupan tijekom hladnog pokretanja.'),
    ReleaseChange('Corrected media-service engine restart callbacks and removed the phone activity shortcut from the media session.','Korrigerade återanrop vid omstart av medietjänsten och tog bort mobilappens genväg från mediesessionen.','Ispravljeni pozivi pri ponovnom pokretanju medijskog servisa i uklonjen prečac prema mobilnom sučelju iz medijske sesije.'),
    ReleaseChange('Added Android Auto diagnostics.','Lade till diagnostik för Android Auto.','Dodani dijagnostički zapisi za Android Auto.'),
  ]),
];

List<ReleaseNotes> latestReleaseNotes()=>releaseHistory.take(3).toList(growable:false);
