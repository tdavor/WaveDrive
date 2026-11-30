import 'package:flutter_test/flutter_test.dart';
import 'package:wavedrive/live_resume_policy.dart';

void main(){
  test('temporary interruption resumes only a previously requested stream',(){
    final policy=LiveResumePolicy();
    expect(policy.beginTransient(playbackRequested:false),isFalse);
    expect(policy.endTransient(),isFalse);
    expect(policy.beginTransient(playbackRequested:true),isTrue);
    expect(policy.interrupted,isTrue);
    expect(policy.endTransient(),isTrue);
    expect(policy.interrupted,isFalse);
    expect(policy.endTransient(),isFalse);
  });
  test('duplicate focus loss does not erase the original resume intent',(){
    final policy=LiveResumePolicy();
    expect(policy.beginTransient(playbackRequested:true),isTrue);
    expect(policy.beginTransient(playbackRequested:false),isFalse);
    expect(policy.endTransient(),isTrue);
  });
  test('manual pause, stop or permanent loss cancels automatic resume',(){
    final policy=LiveResumePolicy();
    policy.beginTransient(playbackRequested:true);
    policy.cancel();
    expect(policy.interrupted,isFalse);
    expect(policy.endTransient(),isFalse);
  });
  test('separate calls each consume exactly one resume intent',(){
    final policy=LiveResumePolicy();
    for(var i=0;i<3;i++){
      expect(policy.beginTransient(playbackRequested:true),isTrue);
      expect(policy.endTransient(),isTrue);
      expect(policy.endTransient(),isFalse);
    }
  });
}
