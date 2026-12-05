#!/bin/sh
# RelaxNowPlaying.m 을 다시 만들어 앱 리소스에 넣는다(arm64 + x86_64, macOS 14 이상).
# Xcode 는 실행 파일(Mach-O)을 리소스로 두면 앱에 링크해 버려서, LZFSE 로 압축해 넣는다.
# 앱은 켜질 때 ~/Library/Caches/com.jobokcoder.relax/ 에 풀어서 perl 로 불러 쓴다.
set -e
cd "$(dirname "$0")"
mkdir -p build
clang -dynamiclib -fobjc-arc -framework Foundation -mmacosx-version-min=14.0 \
  -arch arm64 -arch x86_64 -O2 RelaxNowPlaying.m -o build/RelaxNowPlaying.dylib
xcrun swift compress.swift build/RelaxNowPlaying.dylib ../../Relax/Resources/NowPlaying/RelaxNowPlaying.lzfse
echo "만들었어요: Relax/Resources/NowPlaying/RelaxNowPlaying.lzfse"
