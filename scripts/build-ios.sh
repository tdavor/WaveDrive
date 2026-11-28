#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter create --platforms=ios --org com.wavedrive --project-name wavedrive --no-pub .
python3 - <<'PY'
from pathlib import Path
import plistlib
p = Path('ios/Runner/Info.plist')
with p.open('rb') as f:
    data = plistlib.load(f)
data['CFBundleDisplayName'] = 'WaveRide'
data['CFBundleName'] = 'WaveRide'
data['UIBackgroundModes'] = sorted(set(data.get('UIBackgroundModes', []) + ['audio']))
ats = data.setdefault('NSAppTransportSecurity', {})
ats['NSAllowsArbitraryLoadsForMedia'] = True
ats['NSAllowsLocalNetworking'] = True
with p.open('wb') as f:
    plistlib.dump(data, f)
PY
flutter pub get
flutter test test/global_search_test.dart
flutter build ios --simulator --debug
