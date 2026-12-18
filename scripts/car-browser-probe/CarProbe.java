package com.wavedrive.carprobe;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.ComponentName;
import android.content.Intent;
import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.content.res.XmlResourceParser;
import android.media.browse.MediaBrowser;
import android.media.session.MediaController;
import android.media.session.PlaybackState;
import android.os.Bundle;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import org.xmlpull.v1.XmlPullParser;

/** Independent framework client, not linked to WaveDrive or its Dart engine. */
public final class CarProbe extends Instrumentation {
    private static final String PKG = "com.wavedrive.wavedrive";
    private static final String SERVICE = "com.ryanheise.audioservice.AudioService";
    private MediaBrowser browser;

    @Override public void onCreate(Bundle args) {
        super.onCreate(args);
        start();
    }

    private static void check(boolean ok, String message) {
        if (!ok) throw new AssertionError(message);
    }

    private static void await(CountDownLatch latch, String label) throws InterruptedException {
        check(latch.await(45, TimeUnit.SECONDS), "Timed out: " + label);
    }

    private void verifyDiscovery(Context ctx) throws Exception {
        PackageManager pm = ctx.getPackageManager();
        List<ResolveInfo> services = pm.queryIntentServices(
                new Intent("android.media.browse.MediaBrowserService").setPackage(PKG), 0);
        check(services.size() == 1, "Expected exactly one exported media service: " + services.size());
        ResolveInfo result = services.get(0);
        check(SERVICE.equals(result.serviceInfo.name), "Wrong service");
        check(result.serviceInfo.enabled && result.serviceInfo.exported, "Media service not enabled/exported");
        check("WaveDrive".contentEquals(result.serviceInfo.loadLabel(pm)), "Wrong media service label");
        check(result.serviceInfo.icon != 0 && result.serviceInfo.loadIcon(pm) != null, "Missing media launcher icon");
        check("wavedrive_car_launcher".equals(pm.getResourcesForApplication(PKG)
                .getResourceEntryName(result.serviceInfo.icon)), "Wrong launcher icon resource");

        ApplicationInfo app = pm.getApplicationInfo(PKG, PackageManager.GET_META_DATA);
        check(app.enabled, "WaveDrive is disabled");
        int attribution = app.metaData.getInt("androidx.car.app.TintableAttributionIcon");
        check(attribution != 0 && pm.getResourcesForApplication(app).getDrawable(attribution, null) != null,
                "Missing attribution icon");
        boolean media = false;
        try (XmlResourceParser xml = app.loadXmlMetaData(pm, "com.google.android.gms.car.application")) {
            check(xml != null, "Missing Android Auto media descriptor");
            for (int type = xml.getEventType(); type != XmlPullParser.END_DOCUMENT; type = xml.next()) {
                if (type == XmlPullParser.START_TAG && "uses".equals(xml.getName())
                        && "media".equals(xml.getAttributeValue(null, "name"))) media = true;
            }
        }
        check(media, "Android Auto descriptor has no media capability");
    }

    private String connect(Context ctx) throws Exception {
        CountDownLatch latch = new CountDownLatch(1);
        AtomicReference<String> root = new AtomicReference<>();
        AtomicReference<Throwable> error = new AtomicReference<>();
        runOnMainSync(() -> {
            browser = new MediaBrowser(ctx, new ComponentName(PKG, SERVICE),
                    new MediaBrowser.ConnectionCallback() {
                        @Override public void onConnected() {
                            try {
                                MediaController controller = new MediaController(ctx, browser.getSessionToken());
                                check(PKG.equals(controller.getPackageName()), "Invalid media session owner");
                                PlaybackState state = controller.getPlaybackState();
                                check(state != null, "Missing media session playback state");
                                check((state.getActions() & PlaybackState.ACTION_PLAY_FROM_MEDIA_ID) != 0,
                                        "Session cannot play browsed media IDs");
                                Bundle extras = browser.getExtras();
                                check(extras != null && extras.getBoolean("android.media.browse.CONTENT_STYLE_SUPPORTED"),
                                        "Missing root content capabilities");
                                root.set(browser.getRoot());
                            } catch (Throwable problem) {
                                error.set(problem);
                            } finally {
                                latch.countDown();
                            }
                        }
                        @Override public void onConnectionFailed() {
                            error.set(new AssertionError("Media browser bind failed"));
                            latch.countDown();
                        }
                        @Override public void onConnectionSuspended() {
                            error.set(new AssertionError("Media browser connection suspended"));
                            latch.countDown();
                        }
                    }, new Bundle());
            browser.connect();
        });
        await(latch, "bind to WaveDrive");
        if (error.get() != null) throw new AssertionError("Connection failed", error.get());
        check(root.get() != null, "No browse root");
        return root.get();
    }

    private List<String> browse(String id) throws Exception {
        CountDownLatch latch = new CountDownLatch(1);
        AtomicReference<List<String>> ids = new AtomicReference<>();
        AtomicReference<Throwable> error = new AtomicReference<>();
        runOnMainSync(() -> browser.subscribe(id, new MediaBrowser.SubscriptionCallback() {
            @Override public void onChildrenLoaded(String parent, List<MediaBrowser.MediaItem> children) {
                try {
                    List<String> result = new ArrayList<>();
                    for (MediaBrowser.MediaItem child : children) {
                        check(child.isBrowsable(), "Expected browsable child: " + child.getMediaId());
                        result.add(child.getMediaId());
                    }
                    ids.set(result);
                } catch (Throwable problem) {
                    error.set(problem);
                } finally {
                    latch.countDown();
                }
            }
            @Override public void onError(String parent) {
                error.set(new AssertionError("Browser onError: " + parent));
                latch.countDown();
            }
        }));
        await(latch, "browse " + id);
        runOnMainSync(() -> browser.unsubscribe(id));
        if (error.get() != null) throw new AssertionError(id, error.get());
        check(ids.get() != null, "No children response");
        return ids.get();
    }

    private void disconnect() {
        if (browser != null) {
            runOnMainSync(() -> browser.disconnect());
            browser = null;
        }
    }

    @Override public void onStart() {
        Bundle report = new Bundle();
        int code = Activity.RESULT_CANCELED;
        try {
            Context ctx = getTargetContext();
            verifyDiscovery(ctx);
            // Reconnection must work without ever launching the phone UI.
            for (int pass = 0; pass < 2; pass++) {
                String root = connect(ctx);
                check(browse(root).equals(Arrays.asList("car_presets", "favorites", "recent", "discover")),
                        "Wrong root folders");
                check(browse("discover").equals(Arrays.asList("popular", "countries", "genres")),
                        "Wrong discover folders");
                check(browse("countries").contains("country:SE"), "Dart-backed country list missing");
                disconnect();
            }
            report.putString("stream", "WAVEDRIVE_CAR_PROBE_PASS: discovery, icons, token, native root, Dart submenu and reconnect\n");
            code = Activity.RESULT_OK;
        } catch (Throwable error) {
            report.putString("stream", android.util.Log.getStackTraceString(error));
        } finally {
            disconnect();
            finish(code, report);
        }
    }
}
