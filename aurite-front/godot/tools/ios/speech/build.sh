#!/bin/sh
# Builds the iOS speech GDExtension (static library in an xcframework) on macOS and writes
# res://speech.gdextension next to it. Run from aurite-front/godot with $GODOT set (to dump
# gdextension_interface.h). Only the iOS workflow runs this: Android and desktop never see the file.
set -e
D=tools/ios/speech
OUT=bin/ios
mkdir -p "$OUT" /tmp/afspeech
"$GODOT" --headless --dump-gdextension-interface >/dev/null 2>&1 || true
mv gdextension_interface.h /tmp/afspeech/
CF="-arch arm64 -isysroot $(xcrun --sdk iphoneos --show-sdk-path) -miphoneos-version-min=14.0 -O2 -fvisibility=hidden -I/tmp/afspeech"
xcrun clang $CF -std=c11 -c $D/af_speech.c -o /tmp/afspeech/af_speech.o
xcrun clang $CF -fobjc-arc -fmodules -c $D/af_speech_ios.m -o /tmp/afspeech/af_speech_ios.o
rm -rf /tmp/afspeech/libafspeech.a "$OUT/afspeech.xcframework"
xcrun libtool -static -o /tmp/afspeech/libafspeech.a /tmp/afspeech/af_speech.o /tmp/afspeech/af_speech_ios.o
xcodebuild -create-xcframework -library /tmp/afspeech/libafspeech.a -output "$OUT/afspeech.xcframework"
cat > speech.gdextension <<GDX
[configuration]
entry_symbol = "af_speech_init"
compatibility_minimum = "4.7"

[libraries]
ios.arm64 = "res://$OUT/afspeech.xcframework"
GDX
echo "speech GDExtension ready: $OUT/afspeech.xcframework"
