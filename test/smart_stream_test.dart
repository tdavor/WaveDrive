import 'package:flutter_test/flutter_test.dart';
import 'package:wavedrive/radio_api.dart';
import 'package:wavedrive/smart_stream.dart';
void main(){
  const original=Station('a','Radio Test','https://radio.example/a','Croatia','',bitrate:192);
  const low=Station('b','Radio Test (64 kbps)','https://radio.example/b','Croatia','',bitrate:64);
  const other=Station('c','Radio Test Rock','https://radio.example/c','Croatia','');
  const foreign=Station('d','Radio Test','https://radio.example/d','Sweden','');
  test('match station and country, skip duplicates and rotate after failure',(){
    final rows=streamChoices(original,[other,foreign,low,low],saveData:false);
    expect(rows,[original,low]);
    expect(nextStream(rows,original.url),low);
    expect(nextStream(rows,low.url),original);
    expect(nextStream([original],original.url),original);
  });
  test('mobile saver prefers lower known rate',(){
    expect(streamChoices(original,[low],saveData:true).first,low);
  });
  test('never send custom station to directory or share embedded credentials',(){
    const custom=Station('custom:1','Radio Test','https://user:pass@radio.example/a','Croatia','');
    expect(streamChoices(custom,[low],saveData:true),[custom]);
    expect(stationLink(custom),isNull);
    expect(stationLink(original),original.url);
  });
}
