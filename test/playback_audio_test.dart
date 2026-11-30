import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wavedrive/playback_audio.dart';

void main(){
  test('scheduled radio alarm uses the platform alarm stream',(){
    final config=radioAudioConfiguration(alarm:true);
    expect(config.androidAudioAttributes?.usage,AndroidAudioUsage.alarm);
    expect(config.androidAudioFocusGainType,AndroidAudioFocusGainType.gainTransient);
  });
  test('normal playback and playback after an alarm use media attributes',(){
    final alarm=radioAudioConfiguration(alarm:true);
    final media=radioAudioConfiguration(alarm:false);
    expect(alarm.androidAudioAttributes?.usage,isNot(media.androidAudioAttributes?.usage));
    expect(media.androidAudioAttributes?.usage,AndroidAudioUsage.media);
    expect(media.androidAudioFocusGainType,AndroidAudioFocusGainType.gain);
  });
}
