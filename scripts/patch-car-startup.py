"""Minimal audio_service 0.18.19 Android Auto startup corrections.

Fail loudly if upstream code changes: never silently ship an unpatched build.
"""
import json
from pathlib import Path
from urllib.parse import urljoin, urlparse, unquote

config = Path('.dart_tool/package_config.json').resolve()
pkg = next(p for p in json.loads(config.read_text())['packages'] if p['name'] == 'audio_service')
root = Path(unquote(urlparse(urljoin(config.as_uri(), pkg['rootUri'])).path))
java = root / 'android/src/main/java/com/ryanheise/audioservice'

def change(path, edits):
    code = path.read_text()
    for old, new in edits:
        if new in code:
            continue
        assert code.count(old) == 1, f'Unexpected upstream source: {path.name}: {old[:90]}'
        code = code.replace(old, new, 1)
    path.write_text(code)

change(java / 'AudioService.java', [
    ('''        flutterEngine = AudioServicePlugin.getFlutterEngine(this);
        System.out.println("flutterEngine warmed up");''',
     '''        // Discovery must not block on Flutter VM startup. Root browsing
        // is native; initialize the shared engine only when needed.
        android.util.Log.i("WaveDriveCar", "Media service ready for discovery");'''),
    ('    @Override\n    public int onStartCommand(final Intent intent, int flags, int startId) {',
     '''    private boolean ensureWaveDriveEngine() {
        // The Activity and car must use the same engine and handler. Rebind
        // the listener if the service was recreated while the engine survived.
        try {
            flutterEngine = AudioServicePlugin.getFlutterEngine(this);
            return AudioServicePlugin.attachWaveDriveServiceListener();
        } catch (RuntimeException e) {
            android.util.Log.e("WaveDriveCar", "Unable to initialize audio engine", e);
            return false;
        }
    }

    @Override
    public int onStartCommand(final Intent intent, int flags, int startId) {'''),
    ('''        if (listener == null) {
            result.sendResult(new ArrayList<>());
            return;
        }
        listener.onLoadChildren(parentMediaId, result, options);''',
     '''        if (!ensureWaveDriveEngine()) {
            result.sendResult(new ArrayList<>());
            return;
        }
        listener.onLoadChildren(parentMediaId, result, options);'''),
    ('''        if (listener == null) {
            result.sendResult(null);
            return;
        }
        listener.onLoadItem(itemId, result);''',
     '''        if (!ensureWaveDriveEngine()) {
            result.sendResult(null);
            return;
        }
        listener.onLoadItem(itemId, result);'''),
    ('''        if (listener == null) {
            result.sendResult(new ArrayList<>());
            return;
        }
        listener.onSearch(query, extras, result);''',
     '''        if (!ensureWaveDriveEngine()) {
            result.sendResult(new ArrayList<>());
            return;
        }
        listener.onSearch(query, extras, result);'''),
    ('''        public void onPlay() {
            if (listener == null) return;''',
     '''        public void onPlay() {
            if (!ensureWaveDriveEngine()) return;'''),
    ('''        public void onPlayFromMediaId(final String mediaId, final Bundle extras) {
            if (listener == null) return;''',
     '''        public void onPlayFromMediaId(final String mediaId, final Bundle extras) {
            if (!ensureWaveDriveEngine()) return;'''),
    ('''        public void onPrepare() {
            if (listener == null) return;''',
     '''        public void onPrepare() {
            if (!ensureWaveDriveEngine()) return;'''),
    ('''        public void onPrepareFromMediaId(String mediaId, Bundle extras) {
            if (listener == null) return;''',
     '''        public void onPrepareFromMediaId(String mediaId, Bundle extras) {
            if (!ensureWaveDriveEngine()) return;'''),
    ('''        public boolean onMediaButtonEvent(Intent mediaButtonEvent) {
            if (listener == null) return false;''',
     '''        public boolean onMediaButtonEvent(Intent mediaButtonEvent) {
            if (!ensureWaveDriveEngine()) return false;'''),
    ('final int cacheSize = maxMemory / 8;', 'final int cacheSize = Math.min(maxMemory / 8, 16 * 1024);'),
    ('public BrowserRoot onGetRoot(String clientPackageName, int clientUid, Bundle rootHints) {',
     '''public BrowserRoot onGetRoot(String clientPackageName, int clientUid, Bundle rootHints) {
        android.util.Log.i("WaveDriveCar", "Media browser root: " + clientPackageName);'''),
    ('public void onLoadChildren(final String parentMediaId, final Result<List<MediaBrowserCompat.MediaItem>> result, Bundle options) {',
     '''public void onLoadChildren(final String parentMediaId, final Result<List<MediaBrowserCompat.MediaItem>> result, Bundle options) {
        // The root must be available even when no phone Activity has started
        // and Dart is still initializing. Keep all playable content in Dart.
        if (BROWSABLE_ROOT_ID.equals(parentMediaId)) {
            String lang = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                    .getString("flutter.language", "en");
            String[] ids = {"car_presets", "favorites", "recent", "popular", "countries", "genres"};
            String[] labels = "sv".equals(lang)
                    ? new String[]{"Bilfavoriter", "Favoriter", "Senaste", "Populära stationer", "Länder", "Genrer"}
                    : "hr".equals(lang)
                    ? new String[]{"Auto stanice", "Omiljene", "Nedavno", "Popularne stanice", "Države", "Žanrovi"}
                    : new String[]{"Car presets", "Favorites", "Recent", "Popular stations", "Countries", "Genres"};
            List<MediaBrowserCompat.MediaItem> children = new ArrayList<>();
            for (int i = 0; i < ids.length; i++) {
                MediaDescriptionCompat description = new MediaDescriptionCompat.Builder()
                        .setMediaId(ids[i]).setTitle(labels[i])
                        .setIconUri(Uri.parse("content://" + getPackageName() + ".artwork/logo"))
                        .build();
                children.add(new MediaBrowserCompat.MediaItem(description,
                        MediaBrowserCompat.MediaItem.FLAG_BROWSABLE));
            }
            android.util.Log.i("WaveDriveCar", "Native browse root returned");
            result.sendResult(children);
            return;
        }'''),
    ('mediaSession.setMetadata(mediaMetadata);',
     '''mediaSession.setMetadata(mediaMetadata);
        Intent widget = new Intent("com.wavedrive.WIDGET_STATE")
                .setClassName(getPackageName(), getPackageName() + ".WaveDriveWidget");
        String station = mediaMetadata.getString("stationName");
        String title = mediaMetadata.getString(MediaMetadataCompat.METADATA_KEY_TITLE);
        String track = mediaMetadata.getString("trackText");
        widget.putExtra("station", station != null ? station : title);
        widget.putExtra("song", track != null ? track : title != null && !title.equals(station) ? title : "");
        widget.putExtra("art", mediaMetadata.getString(MediaMetadataCompat.METADATA_KEY_DISPLAY_ICON_URI));
        sendBroadcast(widget);'''),
    ('mediaSession.setPlaybackState(stateBuilder.build());\n        mediaSession.setRepeatMode(repeatMode);',
     '''mediaSession.setPlaybackState(stateBuilder.build());
        if (wasPlaying != playing) {
            sendBroadcast(new Intent("com.wavedrive.WIDGET_STATE")
                .setClassName(getPackageName(), getPackageName() + ".WaveDriveWidget")
                .putExtra("playing", playing));
        }
        mediaSession.setRepeatMode(repeatMode);'''),
    ('mediaSession.setSessionActivity(contentIntent);',
     '''// The car uses the media browser, not a phone Activity shortcut.
        mediaSession.setSessionActivity(null);'''),
    ('builder.setContentIntent(mediaSession.getController().getSessionActivity());',
     'builder.setContentIntent(contentIntent);'),
])
change(java / 'AudioServicePlugin.java', [
    ('''    private static final String CHANNEL_CLIENT = "com.ryanheise.audio_service.client.methods";''',
     '''    static boolean attachWaveDriveServiceListener() {
        if (audioHandlerInterface == null) return false;
        AudioService.init(audioHandlerInterface);
        return true;
    }

    private static final String CHANNEL_CLIENT = "com.ryanheise.audio_service.client.methods";'''),
    ('''            flutterEngine.getDartExecutor().executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault());
            FlutterEngineCache.getInstance().put(flutterEngineId, flutterEngine);''',
     '''            // Publish the shared engine before starting its Dart entrypoint.
            FlutterEngineCache.getInstance().put(flutterEngineId, flutterEngine);
            flutterEngine.getDartExecutor().executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault());'''),
    ('if (clientInterfaces.size() == 1) {\n            disconnect();',
     '''if (clientInterfaces.size() == 1) {
            // A new engine must queue callbacks until its Dart handler is ready.
            flutterReady = false;
            disconnect();'''),
])
print('Applied WaveDrive native discovery and lazy shared audio engine fixes')
