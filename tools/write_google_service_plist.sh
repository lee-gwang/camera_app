#!/bin/sh
# local.env(키 파일) → ios/CatCam/GoogleService-Info.plist (네이티브 iOS 앱용, git 제외)
# 사용: sh tools/write_google_service_plist.sh [local.env 경로]
set -e
ENV_FILE="${1:-local.env}"
[ -f "$ENV_FILE" ] || { echo "no $ENV_FILE → Firebase 없이 빌드 (LAN만)"; exit 0; }
get() { grep -E "^$1=" "$ENV_FILE" | head -1 | cut -d= -f2-; }
OUT="$(dirname "$0")/../ios/CatCam/GoogleService-Info.plist"
cat > "$OUT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>API_KEY</key><string>$(get FIREBASE_IOS_API_KEY)</string>
	<key>GCM_SENDER_ID</key><string>$(get FIREBASE_SENDER_ID)</string>
	<key>PLIST_VERSION</key><string>1</string>
	<key>BUNDLE_ID</key><string>$(get FIREBASE_IOS_BUNDLE_ID)</string>
	<key>PROJECT_ID</key><string>$(get FIREBASE_PROJECT_ID)</string>
	<key>STORAGE_BUCKET</key><string>$(get FIREBASE_STORAGE_BUCKET)</string>
	<key>IS_ADS_ENABLED</key><false/>
	<key>IS_ANALYTICS_ENABLED</key><false/>
	<key>IS_APPINVITE_ENABLED</key><true/>
	<key>IS_GCM_ENABLED</key><true/>
	<key>IS_SIGNIN_ENABLED</key><true/>
	<key>GOOGLE_APP_ID</key><string>$(get FIREBASE_IOS_APP_ID)</string>
</dict>
</plist>
EOF
echo "wrote $OUT"
