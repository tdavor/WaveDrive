import 'dart:convert';
import 'dart:io';
import 'package:http/io_client.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class WaveUpdate {
  final String version,url;
  final int? size;
  final String? sha256;
  const WaveUpdate(this.version,this.url,{this.size,this.sha256});
}

class UpdateService {
  static const _native=MethodChannel('wavedrive/update');
  static const _repo='https://github.com/tdavor/WaveDrive/releases/download/';
  static List<int>? _version(String value){
    final m=RegExp(r'^v?(\d{1,6})\.(\d{1,6})\.(\d{1,6})$').firstMatch(value);
    if(m==null)return null;
    return [int.parse(m[1]!),int.parse(m[2]!),int.parse(m[3]!)];
  }
  static int _compare(List<int> a,List<int> b){
    for(var i=0;i<a.length;i++){final c=a[i].compareTo(b[i]);if(c!=0)return c;}
    return 0;
  }
  /// Only complete, stable releases from the expected repository are eligible.
  static WaveUpdate? chooseStableRelease(dynamic releases,String installed,String arch){
    if(releases is! List||!['arm64','arm32','x86_64'].contains(arch))return null;
    final current=_version(installed);
    if(current==null)return null;
    WaveUpdate? best;
    var bestVersion=current;
    for(final release in releases){
      if(release is! Map||release['draft']!=false||release['prerelease']!=false)continue;
      final tag=release['tag_name'];
      if(tag is! String||!tag.startsWith('v'))continue;
      final parsed=_version(tag);
      if(parsed==null||_compare(parsed,bestVersion)<=0)continue;
      final assets=release['assets'];
      if(assets is! List)continue;
      final expected='WaveDrive-$tag-$arch.apk';
      for(final asset in assets){
        if(asset is! Map||asset['name']!=expected||asset['state']!='uploaded')continue;
        final url=asset['browser_download_url'];
        if(url!='$_repo$tag/$expected')continue;
        final size=asset['size'];
        if(size is! int||size<=0||size>250*1024*1024)continue;
        final digest=asset['digest'];
        final sha=digest is String&&RegExp(r'^sha256:[0-9a-fA-F]{64}$').hasMatch(digest)?digest.substring(7).toLowerCase():null;
        best=WaveUpdate(tag,url as String,size:size,sha256:sha);bestVersion=parsed;break;
      }
    }
    return best;
  }
  Future<WaveUpdate?> check(String installed) async {
    final device=await _native.invokeMapMethod<String,dynamic>('device');
    if(device?['fromPlay']==true)return null;
    final arch=const {'arm64-v8a':'arm64','armeabi-v7a':'arm32','x86_64':'x86_64'}[device?['abi']];
    if(arch==null)return null;
    // Only the unpublished emulator fixture uses the runner's CONNECT proxy.
    // HTTPS URLs and certificate validation remain unchanged.
    final client=const bool.fromEnvironment('WAVEDRIVE_UPDATE_FIXTURE')
      ?IOClient(HttpClient()..findProxy=(_)=>'PROXY 127.0.0.1:18765')
      :http.Client();
    try{
      final response=await client.get(Uri.https('api.github.com','/repos/tdavor/WaveDrive/releases',{'per_page':'30'}),headers:{'Accept':'application/vnd.github+json','User-Agent':'WaveDrive','Cache-Control':'no-cache'}).timeout(const Duration(seconds:12));
      if(response.statusCode!=200)throw Exception('GitHub HTTP ${response.statusCode}');
      return chooseStableRelease(jsonDecode(response.body),installed,arch);
    }finally{client.close();}
  }
  Future<void> download(WaveUpdate update,{void Function(double?)? onProgress}) async {
    _native.setMethodCallHandler((call) async {
      if(call.method=='updateProgress'){
        final args=call.arguments;
        final received=args is Map?args['received']:null;
        final total=args is Map?args['total']:null;
        onProgress?.call(received is num&&total is num&&total>0
          ?(received/total).clamp(0.0,1.0).toDouble():null);
      }
    });
    try {
      final ok=await _native.invokeMethod<bool>('download',{'url':update.url,'version':update.version,'size':update.size,'sha256':update.sha256});
      if(ok!=true)throw StateError('Update download incomplete');
    } finally {
      _native.setMethodCallHandler(null);
    }
  }
  Future<String?> install()=>_native.invokeMethod<String>('install');
}
