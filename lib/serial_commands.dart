import 'dart:async';

/// All destructive audio-player operations use this queue. A failed operation
/// must not prevent later operations from running.
class SerialCommands {
  Future<void> _tail=Future.value();
  Future<T> run<T>(Future<T> Function() action){
    final result=_tail.then((_)=>action());
    _tail=result.then<void>((_){},onError:(Object _,StackTrace __){});
    return result;
  }
}
