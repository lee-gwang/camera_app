#!/bin/sh
# Xcode Cloud: 저장소를 받은 직후 실행된다. Flutter를 깔고, 빌드 설정과 위젯 확장 타깃을 준비한다.
# (Xcode Cloud는 Runner.xcworkspace 옆의 ci_scripts/ 폴더를 찾는다)
set -e

FLUTTER_VERSION=3.50.2

git clone https://github.com/flutter/flutter.git --depth 1 -b "$FLUTTER_VERSION" "$HOME/flutter"
export PATH="$PATH:$HOME/flutter/bin"
flutter config --no-analytics
flutter precache --ios

cd "$CI_PRIMARY_REPOSITORY_PATH/flutter_app"
flutter pub get
# 빌드 번호: 기존 Swift 앱·GitHub Actions 빌드보다 항상 크게
BUILD_NO=$((2000 + ${CI_BUILD_NUMBER:-0}))
# 키는 Xcode Cloud 환경 변수 LOCAL_ENV(비밀, local.env 내용)로 받는다
[ -n "$LOCAL_ENV" ] && printf '%s\n' "$LOCAL_ENV" > ../local.env
DEFINES=""
[ -f ../local.env ] && DEFINES="--dart-define-from-file=../local.env"
flutter build ios --release --config-only --no-codesign --build-number="$BUILD_NO" $DEFINES

# Native/Shared 소스 + CatCamWidgets(Live Activity) 확장 타깃을 Xcode 프로젝트에 붙인다
export GEM_HOME="$HOME/.gem"
export PATH="$GEM_HOME/bin:$PATH"
ruby -e "require 'xcodeproj'" 2>/dev/null || gem install xcodeproj --no-document
cd ios
ruby ci/setup_targets.rb

# SPM 플러그인·매크로 신뢰 확인 건너뛰기 (클라우드에서는 "Trust" 버튼을 누를 수 없음)
defaults write com.apple.dt.Xcode IDESkipPackagePluginFingerprintValidatation -bool YES
defaults write com.apple.dt.Xcode IDESkipMacroFingerprintValidation -bool YES

exit 0
