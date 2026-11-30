import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'radio_api.dart';
import 'serial_commands.dart';

/// Bounded, read-only artwork cache shared with Android Auto.
class CarArtwork {
  CarArtwork(this.fallback);
  final Uri? fallback;
  final _pending=<String,Future<bool>>{};
  final _failed=<String,DateTime>{};
  final _jobs=<({String key,Future<void> Function() run})>[];
  final _disk=SerialCommands();
  final _files=<String,FileStat>{};
  bool _indexed=false;
  int _running=0;
  static const maxBytes=50*1024*1024;
  static const maxFiles=600;
  static const maxQueued=120;
  static const _authority='com.wavedrive.wavedrive.artwork';
  Directory? get _directory=>fallback==null||fallback!.scheme!='file'?null:
    Directory('${File.fromUri(fallback!).parent.path}/car_artwork');
  /// Include artwork URL in the key so edits cannot reuse an obsolete logo.
  static String cacheKey(Station s){
    var hash=2166136261;
    for(final byte in utf8.encode(s.logo.trim())){hash=((hash^byte)*16777619)&0xffffffff;}
    final id=base64Url.encode(utf8.encode(s.id)).replaceAll('=','');
    return id.isEmpty?'':'${id}_${hash.toRadixString(16)}_v2';
  }
  Uri get logo=>Uri(scheme:'content',host:_authority,path:'/logo');
  Uri uri(Station s){
    final key=cacheKey(s);
    return key.isEmpty||key.length>180||_file(s)?.existsSync()!=true?logo:Uri(scheme:'content',host:_authority,path:'/$key',queryParameters:{'v':'1'});
  }
  File? _file(Station s){
    final dir=_directory,key=cacheKey(s);
    return dir==null||key.isEmpty||key.length>180?null:File('${dir.path}/$key.png');
  }
  String? localPath(Station s){
    final file=_file(s);
    if(file!=null&&file.existsSync())return file.path;
    final fallbackFile=fallback==null||fallback!.scheme!='file'?null:File.fromUri(fallback!);
    return fallbackFile?.existsSync()==true?fallbackFile!.path:null;
  }
  Future<void> maintain()=>_disk.run(_prune);
  Future<void> _prune()async{
    final dir=_directory;
    if(dir==null)return;
    if(!_indexed){
      _indexed=true;
      if(await dir.exists()){
        await for(final entity in dir.list(followLinks:false)){
          if(entity is! File)continue;
          try{
            if(entity.path.endsWith('.tmp')){await entity.delete();continue;}
            if(entity.path.endsWith('.png'))_files[entity.path]=await entity.stat();
          }catch(_){}
        }
      }
    }
    var total=_files.values.fold<int>(0,(n,s)=>n+s.size);
    final oldest=_files.entries.toList()..sort((a,b)=>a.value.modified.compareTo(b.value.modified));
    for(final entry in oldest){
      if(total<=maxBytes&&_files.length<=maxFiles)break;
      try{
        final file=File(entry.key);
        if(await file.exists())await file.delete();
        _files.remove(entry.key);total-=entry.value.size;
      }catch(_){}
    }
  }
  Future<bool> prepare(Station s,{bool priority=false}){
    final file=_file(s),url=Uri.tryParse(s.logo.trim()),key=cacheKey(s);
    if(file==null||url==null||!['http','https'].contains(url.scheme)||url.host.isEmpty||file.existsSync())return Future.value(false);
    final failure=_failed[key];
    if(failure!=null&&DateTime.now().difference(failure)<const Duration(minutes:10))return Future.value(false);
    _failed.remove(key);
    final existing=_pending[key];
    if(existing!=null){
      if(priority){final i=_jobs.indexWhere((job)=>job.key==key);if(i>0)_jobs.insert(0,_jobs.removeAt(i));}
      return existing;
    }
    if(_jobs.length>=maxQueued)return Future.value(false);
    final completer=Completer<bool>();
    _pending[key]=completer.future;
    Future<void> job() async {
      bool changed=false;
      try{changed=await _download(url,file);}
      catch(e){debugPrint('WaveDrive artwork unavailable');}
      finally{
        if(!changed){
          _failed[key]=DateTime.now();
          while(_failed.length>256){_failed.remove(_failed.keys.first);}
        }
        _pending.remove(key);
        completer.complete(changed);
      }
    }
    if(priority){_jobs.insert(0,(key:key,run:job));}else{_jobs.add((key:key,run:job));}
    _pump();
    return completer.future;
  }
  void _pump(){
    while(_running<6&&_jobs.isNotEmpty){
      final job=_jobs.removeAt(0);_running++;
      unawaited(job.run().whenComplete((){_running--;_pump();}));
    }
  }
  Future<bool> _download(Uri url,File file) async {
    final client=HttpClient()..connectionTimeout=const Duration(seconds:3);
    try{
      final request=await client.getUrl(url).timeout(const Duration(seconds:4));
      request.headers.set('User-Agent','WaveDrive');
      final response=await request.close().timeout(const Duration(seconds:4));
      if(response.statusCode!=200||response.contentLength>2*1024*1024)return false;
      final bytes=BytesBuilder(copy:false);
      await response.timeout(const Duration(seconds:4)).forEach((chunk){
        if(bytes.length+chunk.length>2*1024*1024)throw StateError('Artwork too large');
        bytes.add(chunk);
      }).timeout(const Duration(seconds:6));
      final buffer=await ui.ImmutableBuffer.fromUint8List(bytes.takeBytes());
      try{
        final descriptor=await ui.ImageDescriptor.encoded(buffer);
        try{
          if(descriptor.width<=0||descriptor.height<=0||descriptor.width>4096||descriptor.height>4096||descriptor.width*descriptor.height>8000000)return false;
          final scale=(384/(descriptor.width>descriptor.height?descriptor.width:descriptor.height)).clamp(0.0,1.0);
          final codec=await descriptor.instantiateCodec(targetWidth:(descriptor.width*scale).round().clamp(1,384).toInt(),targetHeight:(descriptor.height*scale).round().clamp(1,256).toInt());
          try{
            final frame=await codec.getNextFrame();
            try{
              final png=await frame.image.toByteData(format:ui.ImageByteFormat.png);
              if(png==null)return false;
              return await _disk.run(()async{
                await _prune();
                await file.parent.create(recursive:true);
                final temp=File('${file.path}.tmp');
                try{
                  await temp.writeAsBytes(png.buffer.asUint8List(png.offsetInBytes,png.lengthInBytes),flush:true);
                  await temp.rename(file.path);
                  _files[file.path]=await file.stat();
                  await _prune();
                  return await file.exists();
                }finally{if(await temp.exists())await temp.delete();}
              });
            }finally{frame.image.dispose();}
          }finally{codec.dispose();}
        }finally{descriptor.dispose();}
      }finally{buffer.dispose();}
    }finally{client.close(force:true);}
  }
}
