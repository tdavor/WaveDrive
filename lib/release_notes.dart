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
