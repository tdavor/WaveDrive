import 'package:audio_session/audio_session.dart';

/// Use the system alarm volume for scheduled wake-up playback, not a copied
/// or forced media volume. Android remains responsible for DND and routing.
AudioSessionConfiguration radioAudioConfiguration({required bool alarm}) {
  if(!alarm)return const AudioSessionConfiguration.music();
  return const AudioSessionConfiguration(
    androidAudioAttributes: AndroidAudioAttributes(
      contentType: AndroidAudioContentType.music,
      usage: AndroidAudioUsage.alarm,
    ),
    androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransient,
  );
}
