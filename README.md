# island-repack

Make RedMagic OS's **Magic Island** show media controls for music apps it normally ignores (Metrolist, ArchiveTune, etc.) by giving the app the package name of one the island already accepts.

## Why this works

On the RedMagic 12 Pro, Magic Island only shows media from a hardcoded list of music apps (Spotify, YouTube Music, Apple Music, NetEase, QQ Music, SoundCloud...). The list lives in `SystemUI_MFV.apk` (`classes6.dex`) and is matched on the **package name**, not on the media session itself. Apps like Metrolist publish a perfectly normal media session and still get ignored.

`repack.sh` rewrites the package name inside the APK's `AndroidManifest.xml`, re-signs it, and you install it as a separate app. No root needed.

Confirmed on a RedMagic 12 Pro: Metrolist 14.0.1 (repacked as `com.soundcloud.android`) and ArchiveTune 16.1.0 both show on Magic Island. Other apps and devices: untested, reports welcome.

## Use (Termux)

```
pkg install python openjdk-21 apksigner
termux-setup-storage
cd ~/storage/downloads
bash repack.sh <input.apk> [new] [old]
```

- `new`: short name or full package. Default `soundcloud`.
- `old`: the app's current package. Default `com.metrolist.music`. **Required for any other app**, e.g.
  `bash repack.sh ArchiveTune.apk apple moe.rukamori.archivetune`

Short names: `spotify` `ytm` `apple` `netease` `soundcloud` `qq` `qqlite` `qqlite2` `qqpad`

Pick a name of an app you don't have installed (or uninstall the real one first). Install the resulting `<name>-<newpkg>.apk` and it installs as a separate app with fresh data.

## What it changes

Only strings in the binary manifest: the package name, the permission `<pkg>.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, and content-provider authorities. It leaves alone anything that is a real class in the app's code, strings the code uses literally, and `.action.` / `.widget.` names. Everything else in the APK is byte-identical. It aligns the zip itself and signs with a key it creates at `~/.repack.jks` (v2/v3).

## Limits

- Needs the app to use plain media sessions (Media3/MediaSession), which most players do.
- Google sign-in, Play Integrity and similar tied to the original package will not work.
- Features that look up the app's own package name literally (e.g. launcher icon switching) may break.
- The allowlist may differ on other RedMagic OS versions, and other brands have their own.
- Don't redistribute repacked APKs. Share the script and run it on your own copy.

## Finding the list yourself

```
adb shell pm path com.android.systemui
adb pull /system_ext/priv-app/SystemUI_MFV/ .
unzip -o SystemUI_MFV/SystemUI_MFV.apk 'classes*.dex' -d dex
grep -l "com.spotify.music" dex/*
```

## License

Unlicense (public domain). Do whatever you want with it.
