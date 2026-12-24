set -ex
# Temporary: screenshots with invented subscriptions
mkdir -p /tmp/out
python3 .shots/demo.py /tmp/demo.json
python3 - <<'P'
p='Sources/Store.swift'; s=open(p).read()
s=s.replace("    init() {\n","    init() {\n        if let d = ProcessInfo.processInfo.environment[\"CUOTA_DEMO\"] { try? FileManager.default.removeItem(at: file); try? FileManager.default.copyItem(at: URL(fileURLWithPath: d), to: file) }\n",1)
open(p,'w').write(s)
p=open('project.yml').read()
p=p.replace("    scheme: {}\n","    scheme: {testTargets: [Shots]}\n")
p+="""  Shots:
    type: bundle.ui-testing
    platform: iOS
    sources: [.shots/Shots.swift]
    dependencies: [{target: Cuota}]
    settings: {PRODUCT_BUNDLE_IDENTIFIER: app.cuota.shots, GENERATE_INFOPLIST_FILE: YES, SWIFT_VERSION: "5.0"}
"""
open('project.yml','w').write(p)
P
xcodegen generate
xcrun simctl list devices available | grep -i iphone
DEV=$(xcrun simctl list devices available | grep -E 'iPhone 1[67] \(' | tail -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl boot $DEV; xcrun simctl bootstatus $DEV
xcrun simctl status_bar $DEV override --time 9:41 --batteryLevel 100
xcodebuild -project Cuota.xcodeproj -scheme Cuota -destination "id=$DEV" -derivedDataPath /tmp/dd CODE_SIGNING_ALLOWED=NO $(for t in $TESTS; do echo -only-testing:Shots/Shots/$t; done) test 2>&1 | grep -E 'error|warning: |Test |failed|passed|SUCC' || true
ls /tmp/out
set +x
for f in /tmp/out/*.png; do
  n=$(basename $f .png)
  sips -Z 1300 -s format jpeg -s formatOptions 75 $f --out /tmp/$n.jpg >/dev/null
  echo "IMG-START $n"; base64 -b 20000 -i /tmp/$n.jpg; echo "IMG-END $n"
done
