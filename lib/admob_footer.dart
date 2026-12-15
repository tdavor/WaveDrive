import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

// No ad requests unless an explicit build configuration is supplied.
const waveBannerId = String.fromEnvironment('WAVEDRIVE_BANNER_ID');
bool get waveAdsEnabled => waveBannerId.isNotEmpty &&
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

final waveAds = WaveAdConsent();

class WaveAdConsent {
  final ready = ValueNotifier<bool>(false);
  final privacyRequired = ValueNotifier<bool>(false);
  bool _started = false;
  bool _initialized = false;
  bool _showingPrivacy = false;

  // Invoke only from a visible, resumed phone route, not from main() or
  // Android Auto's headless Flutter engine.
  Future<void> start() async {
    if (!waveAdsEnabled || _started) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    _started = true;
    try {
      final updated = Completer<bool>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () { if (!updated.isCompleted) updated.complete(true); },
        (error) {
          debugPrint('WaveDrive consent update: ${error.errorCode}');
          if (!updated.isCompleted) updated.complete(false);
        },
      );
      if (!await updated.future) return; // Fail closed on consent errors.
      await _updatePrivacyRequirement();
      final form = Completer<bool>();
      ConsentForm.loadAndShowConsentFormIfRequired((error) {
        if (error != null) debugPrint('WaveDrive consent form: ${error.errorCode}');
        if (!form.isCompleted) form.complete(error == null);
      });
      if (!await form.future) return;
      await _refreshPermission();
    } catch (error) {
      debugPrint('WaveDrive advertising unavailable: $error');
      ready.value = false;
    }
  }

  Future<void> _updatePrivacyRequirement() async {
    privacyRequired.value =
        await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
            PrivacyOptionsRequirementStatus.required;
  }

  Future<void> _refreshPermission() async {
    await _updatePrivacyRequirement();
    if (!await ConsentInformation.instance.canRequestAds()) {
      ready.value = false;
      return;
    }
    if (!_initialized) {
      await MobileAds.instance.initialize();
      _initialized = true;
    }
    ready.value = true;
  }

  Future<bool> showPrivacyOptions() async {
    if (!waveAdsEnabled || _showingPrivacy) return false;
    _showingPrivacy = true;
    ready.value = false; // Remove banners while preferences are changed.
    try {
      final done = Completer<bool>();
      ConsentForm.showPrivacyOptionsForm((error) {
        if (!done.isCompleted) done.complete(error == null);
      });
      if (!await done.future) return false;
      await _refreshPermission();
      return true;
    } catch (error) {
      debugPrint('WaveDrive privacy options: $error');
      return false;
    } finally {
      _showingPrivacy = false;
    }
  }
}

// A fixed 320 x 50 banner, separated from controls. The main tab bar is
// unchanged; pages without a tab bar use the same safe-area footer.
// Only the current foreground phone route can mount an ad.
class WaveAdFooter extends StatefulWidget {
  final Widget? navigation;
  const WaveAdFooter({super.key, this.navigation});

  @override
  State<WaveAdFooter> createState() => _WaveAdFooterState();
}

class _WaveAdFooterState extends State<WaveAdFooter> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = waveAdsEnabled &&
        (ModalRoute.isCurrentOf(context) ?? false) &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        MediaQuery.viewInsetsOf(context).bottom == 0 &&
        MediaQuery.sizeOf(context).width >= 336 &&
        MediaQuery.sizeOf(context).height >= 400;
    if (active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false) &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          unawaited(waveAds.start());
        }
      });
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (active)
        ValueListenableBuilder<bool>(
          valueListenable: waveAds.ready,
          builder: (context, ready, child) => ready
              ? _BannerSlot(bottomSafeArea: widget.navigation == null)
              : const SizedBox.shrink(),
        ),
      if (widget.navigation != null) widget.navigation!,
    ]);
  }
}

class _BannerSlot extends StatefulWidget {
  final bool bottomSafeArea;
  const _BannerSlot({required this.bottomSafeArea});

  @override
  State<_BannerSlot> createState() => _BannerSlotState();
}

class _BannerSlotState extends State<_BannerSlot> {
  BannerAd? _ad;
  bool _loaded = false;
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    // Avoid requesting ads on screens the user only passes through.
    _delay = Timer(const Duration(milliseconds: 700), _load);
  }

  Future<void> _load() async {
    if (!mounted || !waveAds.ready.value) return;
    try {
      final ad = BannerAd(
        adUnitId: waveBannerId,
        size: AdSize.banner,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            if (mounted && identical(ad, _ad)) {
              setState(() => _loaded = true);
            }
          },
          onAdFailedToLoad: (ad, error) {
            if (identical(ad, _ad)) {
              _ad = null;
              unawaited(ad.dispose());
              if (mounted) setState(() => _loaded = false);
            }
            debugPrint('WaveDrive banner unavailable: ${error.code}');
          },
        ),
      );
      _ad = ad;
      await ad.load();
    } catch (error) {
      final ad = _ad;
      _ad = null;
      if (ad != null) unawaited(ad.dispose());
      if (mounted) setState(() => _loaded = false);
      debugPrint('WaveDrive banner: $error');
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    final ad = _ad;
    _ad = null;
    if (ad != null) unawaited(ad.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      bottom: widget.bottomSafeArea,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SizedBox(
          width: ad.size.width.toDouble(),
          height: ad.size.height.toDouble(),
          child: AdWidget(ad: ad),
        ),
      ),
    );
  }
}
