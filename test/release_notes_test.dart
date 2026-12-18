import 'package:flutter_test/flutter_test.dart';
import 'package:wavedrive/release_notes.dart';

void main(){
  test('latest three releases are always displayed in descending order',(){
    final latest=latestReleaseNotes();
    expect(latest.map((r)=>r.version).toList(),['1.2.12','1.2.11','1.2.10']);
    expect(releaseHistory.any((r)=>r.version=='1.0.11'),isTrue);
  });
  test('all archived changes have English, Swedish and Croatian translations',(){
    for(final release in releaseHistory){
      expect(release.changes,isNotEmpty);
      for(final change in release.changes){
        for(final lang in ['en','sv','hr']){
          expect(change.localized(lang).trim(),isNotEmpty);
        }
      }
    }
  });
}
