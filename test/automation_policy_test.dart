import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:wavedrive/automation_policy.dart';
import 'package:wavedrive/radio_api.dart';

void main() {
  const a = Station('a','A','https://example.org/a','','');
  const b = Station('b','B','https://example.org/b','','');
  const old = Station('custom:1','Old','https://example.org/old','','');
  const edited = Station('custom:1','New','https://example.org/new','','');
  Station? pick({Station? fixed, Station? last, List<Station> custom = const []}) =>
    automationStation(
      fixed: fixed == null ? null : jsonEncode(fixed.toJson()),
      remembered: last == null ? null : jsonEncode(last.toJson()),
      current: null, recent: [a], custom: custom,
    );

  test('fixed station overrides car history', () {
    expect(pick(fixed:a,last:b)?.id, 'a');
  });
  test('each car prefers its own station over global history', () {
    expect(pick(last:b)?.id, 'b');
    expect(pick()?.id, 'a');
  });
  test('edited custom URL wins and deleted stations are never replayed', () {
    expect(pick(fixed:old,custom:[edited]), edited);
    expect(pick(fixed:old), isNull);
    expect(pick(last:old), a);
  });
  test('only overlapping enabled days at the same time conflict', () {
    Map<String,dynamic> event(int days,{int minute=360,bool enabled=true}) =>
        {'days':days,'minute':minute,'enabled':enabled};
    expect(overlappingEvents([event(31),event(96)]),isFalse);
    expect(overlappingEvents([event(31),event(16)]),isTrue);
    expect(overlappingEvents([event(31),event(31,minute:361)]),isFalse);
    expect(overlappingEvents([event(127),event(1,enabled:false)]),isFalse);
  });
}
