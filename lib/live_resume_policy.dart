/// Tracks whether a temporary loss of audio focus should resume playback.
class LiveResumePolicy {
  bool _interrupted=false;
  bool _resume=false;
  bool get interrupted=>_interrupted;

  /// Duplicate focus-loss events must not overwrite the original intent.
  bool beginTransient({required bool playbackRequested}){
    if(_interrupted||!playbackRequested)return false;
    _interrupted=true;
    _resume=true;
    return true;
  }

  /// A gain event is consumed once and cannot start a previously paused radio.
  bool endTransient(){
    final resume=_interrupted&&_resume;
    cancel();
    return resume;
  }

  /// A manual pause/stop, sleep timer, noisy route or permanent loss wins.
  void cancel(){_interrupted=false;_resume=false;}
}
