#!/bin/bash
# Builds the app for the simulator and captures App Store screenshots on the largest iPhone and iPad.
set -e
xcodebuild -project NextGen.xcodeproj -scheme NextGen -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build | tail -5
APP=$(find build/sim -type d -name "NextGen.app" | grep iphonesimulator | head -1)
echo "App: $APP"
mkdir -p screenshots

SHOTS=(
  "https://nextgenlearninguk.com/|"
  "https://nextgenlearninguk.com/|Beautiful video lessons"
  "https://nextgenlearninguk.com/|Everything your child needs"
  "https://nextgenlearninguk.com/|How it works"
  "https://nextgenlearninguk.com/free-evaluation|"
  "https://nextgenlearninguk.com/pricing|"
)

capture () {
  local NAME=$1 PATTERN=$2
  local DEV
  DEV=$(xcrun simctl list devices available | grep -E "$PATTERN" | tail -1 | grep -oE "[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}")
  echo "== $NAME on $DEV"
  xcrun simctl boot "$DEV" || true
  xcrun simctl bootstatus "$DEV" -b
  xcrun simctl status_bar "$DEV" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true
  xcrun simctl install "$DEV" "$APP"
  local n=0
  for s in "${SHOTS[@]}"; do
    n=$((n+1))
    local URL="${s%%|*}" TEXT="${s#*|}"
    xcrun simctl terminate "$DEV" com.nextgenlearninguk.app 2>/dev/null || true
    xcrun simctl launch "$DEV" com.nextgenlearninguk.app -startURL "$URL" -scrollText "$TEXT"
    sleep 25
    xcrun simctl io "$DEV" screenshot "screenshots/${NAME}_0${n}.png"
  done
  xcrun simctl shutdown "$DEV" || true
}

capture iphone "iPhone [0-9]+ Pro Max"
capture ipad "iPad Pro 13-inch"
ls -la screenshots
