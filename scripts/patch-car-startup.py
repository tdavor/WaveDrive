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
     '''    private final java.util.Set<String> waveBrowseRetries = new java.util.HashSet<>();

    private boolean ensureWaveDriveEngine() {
        // The Activity and car must use the same engine and handler. Rebind
        // the listener if the service was recreated while the engine survived.
        try {
            flutterEngine = AudioServicePlugin.getFlutterEngine(this);
            boolean attached = AudioServicePlugin.attachWaveDriveServiceListener();
            if (!attached) android.util.Log.w("WaveDriveCar", "Audio handler not attached yet");
            return attached;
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
            // Return promptly to the host, then allow one refresh per folder
            // if the shared engine was temporarily unavailable.
            if (waveBrowseRetries.size() < 32 && waveBrowseRetries.add(parentMediaId)) {
                new Handler(Looper.getMainLooper()).postDelayed(() -> {
                    if (instance == this && ensureWaveDriveEngine()) notifyChildrenChanged(parentMediaId);
                }, 750);
            }
            return;
        }
        waveBrowseRetries.remove(parentMediaId);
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
    ('''        public void onPlayFromSearch(final String query, final Bundle extras) {
            if (listener == null) return;''',
     '''        public void onPlayFromSearch(final String query, final Bundle extras) {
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
    ('''PlaybackStateCompat.Builder stateBuilder = new PlaybackStateCompat.Builder()
                .setActions(AUTO_ENABLED_ACTIONS);''',
     '''PlaybackStateCompat.Builder stateBuilder = new PlaybackStateCompat.Builder()
                .setActions(AUTO_ENABLED_ACTIONS)
                .setState(PlaybackStateCompat.STATE_STOPPED, 0, 0f);'''),
    ('case idle: return PlaybackStateCompat.STATE_NONE;', 'case idle: return PlaybackStateCompat.STATE_STOPPED;'),
    ('final int cacheSize = maxMemory / 8;', 'final int cacheSize = Math.min(maxMemory / 8, 16 * 1024);'),
    ('public BrowserRoot onGetRoot(String clientPackageName, int clientUid, Bundle rootHints) {',
     '''public BrowserRoot onGetRoot(String clientPackageName, int clientUid, Bundle rootHints) {
        android.util.Log.i("WaveDriveCar", "Media browser root: " + clientPackageName);'''),
    ('Bundle extras = config.getBrowsableRootExtras();',
     '''Bundle configured = config.getBrowsableRootExtras();
        Bundle extras = configured == null ? new Bundle() : new Bundle(configured);
        // Keep discovery capabilities identical before and after the Dart
        // engine starts. The host can render the media hierarchy immediately.
        extras.putBoolean(CONTENT_STYLE_SUPPORTED, true);
        extras.putInt(CONTENT_STYLE_BROWSABLE_HINT, CONTENT_STYLE_LIST_ITEM_HINT_VALUE);
        extras.putInt(CONTENT_STYLE_PLAYABLE_HINT, CONTENT_STYLE_LIST_ITEM_HINT_VALUE);'''),
    ('public void onLoadChildren(final String parentMediaId, final Result<List<MediaBrowserCompat.MediaItem>> result, Bundle options) {',
     '''public void onLoadChildren(final String parentMediaId, final Result<List<MediaBrowserCompat.MediaItem>> result, Bundle options) {
        // The root must be available even when no phone Activity has started
        // and Dart is still initializing. Keep all playable content in Dart.
        if (BROWSABLE_ROOT_ID.equals(parentMediaId) || "discover".equals(parentMediaId)) {
            String lang = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                    .getString("flutter.language", "en");
            boolean discover = "discover".equals(parentMediaId);
            String[] ids = discover
                    ? new String[]{"popular", "countries", "genres"}
                    : new String[]{"car_presets", "favorites", "recent", "discover"};
            String[] labels = discover
                    ? ("sv".equals(lang) ? new String[]{"Populära stationer", "Länder", "Genrer"}
                    : "hr".equals(lang) ? new String[]{"Popularne stanice", "Države", "Žanrovi"}
                    : new String[]{"Popular stations", "Countries", "Genres"})
                    : ("sv".equals(lang) ? new String[]{"Bilfavoriter", "Favoriter", "Senaste", "Upptäck"}
                    : "hr".equals(lang) ? new String[]{"Auto stanice", "Omiljene", "Nedavno", "Istraži"}
                    : new String[]{"Car presets", "Favorites", "Recent", "Discover"});
            List<MediaBrowserCompat.MediaItem> children = new ArrayList<>();
            for (int i = 0; i < ids.length; i++) {
                MediaDescriptionCompat description = new MediaDescriptionCompat.Builder()
                        .setMediaId(ids[i]).setTitle(labels[i])
                        .setIconUri(Uri.parse("content://" + getPackageName() + ".artwork/logo"))
                        .build();
                children.add(new MediaBrowserCompat.MediaItem(description,
                        MediaBrowserCompat.MediaItem.FLAG_BROWSABLE));
            }
            android.util.Log.i("WaveDriveCar", "Native browse returned " + parentMediaId + " (" + children.size() + " folders)");
            result.sendResult(children);
            // Warm the already-shared engine only after the native catalogue
            // has been delivered. No phone Activity is needed.
            if (BROWSABLE_ROOT_ID.equals(parentMediaId)) {
                new Handler(Looper.getMainLooper()).post(() -> {
                    if (instance == this) ensureWaveDriveEngine();
                });
            }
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
            configureResult = null;
            cancelWaveReconnect();
            disconnect();'''),
])

# audio_service's browser callback previously left suspension unhandled.
# Keep the existing shared engine/player. Rebind only the local browser, with
# at most three retries. Never restart playback or launch a phone Activity.
change(java / 'AudioServicePlugin.java', [
    ('    private final MediaBrowserCompat.ConnectionCallback connectionCallback = new MediaBrowserCompat.ConnectionCallback() {',
     '''    private final Handler waveReconnectHandler = new Handler(Looper.getMainLooper());
    private int waveReconnectAttempts = 0;
    private Runnable waveReconnectTask;

    private void cancelWaveReconnect() {
        if (waveReconnectTask != null) waveReconnectHandler.removeCallbacks(waveReconnectTask);
        waveReconnectTask = null;
        waveReconnectAttempts = 0;
    }

    private void waveConnectionLost(String reason) {
        android.util.Log.w("WaveDriveCar", "Local media browser: " + reason);
        if (applicationContext == null || clientInterface == null || waveReconnectTask != null) return;
        if (mediaController != null) {
            mediaController.unregisterCallback(controllerCallback);
            mediaController = null;
        }
        if (waveReconnectAttempts >= 3) {
            android.util.Log.e("WaveDriveCar", "Local media browser retry limit reached");
            if (configureResult != null) {
                Result pending = configureResult;
                configureResult = null;
                pending.error("Unable to reconnect WaveDrive media service", null, null);
            }
            for (ClientInterface client : clientInterfaces) client.setServiceConnectionFailed(true);
            return;
        }
        final int attempt = ++waveReconnectAttempts;
        waveReconnectTask = () -> {
            waveReconnectTask = null;
            if (applicationContext == null || clientInterface == null) return;
            if (mediaBrowser != null && mediaBrowser.isConnected() && mediaController != null) {
                cancelWaveReconnect();
                return;
            }
            android.util.Log.i("WaveDriveCar", "Local media browser reconnect " + attempt);
            if (mediaBrowser != null) mediaBrowser.disconnect();
            mediaBrowser = null;
            connect();
        };
        waveReconnectHandler.postDelayed(waveReconnectTask, 250L * (1L << (attempt - 1)));
    }

    private final MediaBrowserCompat.ConnectionCallback connectionCallback = new MediaBrowserCompat.ConnectionCallback() {'''),
    ('                mediaController.registerCallback(controllerCallback);',
     '''                mediaController.registerCallback(controllerCallback);
                cancelWaveReconnect();
                for (ClientInterface client : clientInterfaces) client.setServiceConnectionFailed(false);
                android.util.Log.i("WaveDriveCar", "Local media browser connected");'''),
    ('''            // TODO: Handle this
            System.out.println("### UNHANDLED: onConnectionSuspended");''',
     '''            waveConnectionLost("suspended");'''),
    ('''            if (configureResult != null) {
                configureResult.error("Unable to bind to AudioService. Please ensure you have declared a <service> element as described in the README.", null, null);
            } else {
                clientInterface.setServiceConnectionFailed(true);
            }''',
     '''            waveConnectionLost("connection failed");'''),
    ('''                if (configureResult != null) {
                    configureResult.error("onConnected error: " + e.getMessage(), null, null);
                } else {
                    clientInterface.setServiceConnectionFailed(true);
                }''',
     '''                waveConnectionLost("controller initialization failed");'''),
    ('''            // This unbinds from the service allowing AudioService.onDestroy to
            // happen which in turn allows the FlutterEngine to be destroyed.
            disconnect();''',
     '''            // A phone Activity detach must not cancel an in-flight car
            // startup recovery. Normal service unbinding remains unchanged.
            if (waveReconnectTask == null) disconnect();'''),
    ('''                    if (mediaController != null) {
                        result.success(mapOf());
                    } else {
                        configureResult = result;
                    }''',
     '''                    if (mediaController != null) {
                        result.success(mapOf());
                    } else {
                        configureResult = result;
                    }
                    android.util.Log.i("WaveDriveCar", "Dart audio handler configured");'''),
])

print('Applied WaveDrive native discovery, four-tab catalog and bounded browser recovery')
