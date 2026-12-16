set -eu
root=$PWD
export BUNDLE_ID=${BUNDLE_ID:-com.ghotriw.MisakiPOSBench}
runs=$root/Benchmarks/POS/device-runs.sh
d=$root/.build/pos/$1
mkdir -p "$d/phone"
cp Benchmarks/POS/Runner/main.swift .build/pos/input.txt "$d/phone/"
cd "$d/phone"
cat > project.yml <<EOF
name: POSBench
packages:
  MisakiKit:
    path: "$root"
targets:
  POSBench:
    type: application
    platform: iOS
    deploymentTarget: '18.0'
    sources:
      - main.swift
      - input.txt
    dependencies:
      - package: MisakiKit
        product: MisakiKit
    settings:
      PRODUCT_BUNDLE_IDENTIFIER: "$BUNDLE_ID"
      DEVELOPMENT_TEAM: $TEAM
      GENERATE_INFOPLIST_FILE: YES
      INFOPLIST_KEY_UIApplicationSceneManifest_Generation: YES
      INFOPLIST_KEY_UILaunchScreen_Generation: YES
      SWIFT_VERSION: '5.0'
EOF
xcodegen generate
xcodebuild -allowProvisioningUpdates -scheme POSBench -configuration Release -destination "id=$DEVICE" -derivedDataPath derived build > build.log
xcrun devicectl device install app --device "$DEVICE" derived/Build/Products/Release-iphoneos/POSBench.app
sh -e "$runs"
