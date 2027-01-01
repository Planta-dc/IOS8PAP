# TraceLock

A screen-to-paper tracing lightbox for **iOS 8.0 and later**, written in
Objective-C with programmatic UIKit (no storyboards, no XIBs, no Swift) and built
with [Theos](https://theos.dev) on Linux.

Open a photo, position it (drag, pinch, rotate, flip), then tap **Lock**. The
screen jumps to maximum brightness, hides its controls, stops responding to
touch, and you lay a sheet of paper on the glass and trace what shows through.
Because the image cannot move while locked, tracing stays aligned.

**Building your own?** [`docs/MAKING-APPS.md`](docs/MAKING-APPS.md) walks through the
whole process — toolchain setup, Makefile, iOS 8 API rules, the four checks that prove a
build really is an iOS 8 build, packaging, CI and an error catalogue taken from this
repository's own mistakes.

![TraceLock interface schematic](docs/preview.png)

*Schematic of the Adjust screen, not a screenshot: `tools/make-preview.sh` draws it
from rectangles, curves and text with ImageMagick, so it stays in step with the UI and
contains no photography or generated imagery.*

## What it does

| Feature | Behaviour |
|---|---|
| Open | `UIImagePickerController` photo library; the image is normalised (EXIF orientation baked in) and downscaled to ≤2400 px before use |
| Move / zoom / rotate | `UIPanGestureRecognizer` (1–2 fingers), `UIPinchGestureRecognizer` and `UIRotationGestureRecognizer`, all recognised simultaneously and composed into one `CGAffineTransform` |
| Toolbar | Open, Rotate 90°, Flip H, Flip V, Reset, Help, Lock, plus Brightness / Contrast / Opacity sliders |
| Brightness & contrast | `CIColorControls` through a shared `CIContext`, re-rendered at most every 30 ms while a slider moves |
| Lock | Disables every gesture recognizer, installs a full-screen `TouchShieldView`, saves the screen brightness and sets it to 1.0, disables the idle timer, hides toolbar + status bar, freezes the interface orientation |
| Unlock | Shake, or a hardware volume press. Both ignored for the first 1.5 s after locking (and again for 1.5 s after waking from sleep). Three-finger hold for 2 s is the fallback when neither input is available. Saved brightness and volume are restored |
| Persistence | Transform (`NSStringFromCGAffineTransform`), image path in `NSUserDefaults`; the photo itself is written to `Documents/tracelock-photo.jpg` |
| Safe brightness | Restored on unlock, on `applicationWillResignActive`, `applicationDidEnterBackground`, `applicationWillTerminate` (and re-applied on `applicationDidBecomeActive` if still locked) |

## Languages

The interface ships in English, Japanese, Korean and Chinese (both scripts), chosen by
the device's language:

| Locale | Folder |
|---|---|
| English | `Resources/en.lproj` |
| 日本語 | `Resources/ja.lproj` |
| 한국어 | `Resources/ko.lproj` |
| 简体中文 | `Resources/zh-Hans.lproj` |
| 繁體中文 | `Resources/zh-Hant.lproj` |

Every user-visible string goes through `NSLocalizedString`, including the toolbar, the
sliders, the empty state, the alerts, the Help screen, and `NSPhotoLibraryUsageDescription`
via `InfoPlist.strings`. The *key* is the English sentence, so a missing translation falls
back to English rather than to a bare identifier.

`.strings` files here are XML property lists. iOS reads them like any other `.strings`,
and it means `Tests/l10n/check_strings.py` can validate them with `plistlib` on Linux — no
`plutil`, no Mac. That check runs before the build and fails on:

- a key used in the source but absent from `en.lproj`
- a key present in English but missing from, or left over in, another language
- an empty value, an unreadable file, or an `InfoPlist.strings` key the plist lacks

Adding a language: copy `en.lproj`, translate the values, keep the keys untouched, add the
locale to `CFBundleLocalizations` in `Resources/Info.plist`. The check will tell you if you
dropped a key.

**The four translations were written by me, not by native speakers.** They read
naturally as far as I can judge, but the iOS menu names inside the Guided Access
instructions are the part most likely to disagree with what a given device actually shows,
so check those on hardware before trusting them.

## Project tree

```
.
├── Makefile                      Theos application build
├── control                       Debian package metadata (com.example.tracelock)
├── main.m                        UIApplicationMain entry point
├── AppDelegate.h / .m            Window + root view controller
├── RootViewController.h / .m     Adjust/Lock state machine, toolbar, gestures,
│                                 photo import, persistence, unlock inputs
├── TraceImageView.h / .m         The photo: transform, opacity, CIColorControls
├── TouchShieldView.h / .m        Transparent full-screen touch swallower
├── VolumeWatcher.h / .m          AVAudioSession KVO + off-screen MPVolumeView
├── HelpViewController.h / .m     Guided Access explainer
├── WebPImage.h / .m              In-memory WebP decode (no temp file, no JPEG pass)
├── vendor/libwebp/               libwebp's decoder, vendored as C source (BSD-3-Clause)
├── Tests/
│   ├── webp/                     decode_test.c + two .webp fixtures used by CI
│   └── l10n/check_strings.py     Verifies every locale mirrors the source
├── Resources/
│   ├── Info.plist                Bundle id, icons, orientations, usage strings
│   ├── Icon*.png                 App icon, 15 sizes (57…180)
│   ├── Default*.png              Launch images, 9 sizes, flat colour (no artwork)
│   └── {en,ja,ko,zh-Hans,zh-Hant}.lproj
│                                 Translated strings + localised Info.plist text
├── tools/
│   ├── make-assets.sh            Draws the icons and launch images (ImageMagick)
│   └── make-preview.sh           Draws docs/preview.png, the picture above
├── .github/workflows/build.yml   Manual-dispatch CI: builds a .deb/.ipa
├── docs/
│   ├── MAKING-APPS.md            How to build an iOS 8 app this way, start to finish
│   └── preview.png               Interface schematic (generated, not a screenshot)
└── README.md
```

## Supported image formats

The app never opens a file by format: a photo arrives as a `UIImage` (from
`UIImagePickerController`) and is then re-encoded to JPEG when it is saved to
`Documents/`. What you can open is therefore whatever the **device's** iOS can decode,
not what the 12.4 SDK could:

| Format | iOS 8 | Notes |
|---|---|---|
| JPEG (`.jpg`, `.jpeg`) | yes | stored back as JPEG, quality 0.92 |
| PNG (`.png`) | yes | transparency is flattened onto black and lost, saved as JPEG |
| GIF (`.gif`) | yes | first frame only; animation is not preserved |
| TIFF (`.tif`, `.tiff`) | yes | converted to JPEG |
| BMP / DIB | yes | converted to JPEG |
| HEIC / HEIF | **no** | decoding arrived in iOS 11. On iOS 11+ the picker hands over a `UIImage`, so it works there without changes |
| WebP (`.webp`) | **yes** | decoded by the bundled libwebp, in memory; opened from another app, since the photo library never offers one |
| JPEG 2000 | **no** | macOS only |
| RAW / DNG | **no** | needs `CIRAWFilter` from iOS 10 |
| SVG, PDF | **no** | not decodable by `UIImage` |

### WebP

iOS has no WebP decoder before iOS 14, so the app brings its own: libwebp's decoder is
vendored under `vendor/libwebp` and compiled into the binary (see `WebPImage.m`). That
works on stock iOS 8, on a jailbroken device, and on every iOS in between, because
nothing is looked up at runtime and there is no `Depends:` to satisfy.

What happens to a `.webp`:

1. Another app hands it over — "Open in TraceLock" from Mail, Safari, Files, or any file
   manager. There is no photo-library route, because `UIImagePickerController` only
   offers what the system already understands.
2. `AppDelegate` reads the bytes on a background queue (security-scoped access included),
   and `WebPImage` decodes them straight to pixels. **Nothing is written to disk**: no
   temporary `.jpg`, no copy of the file.
3. The pixels go through the ordinary `adoptImage:` path, so the single lossy step is the
   existing `UIImageJPEGRepresentation(image, 0.92)` that stores `Documents/tracelock-photo.jpg`.

Decoding is `WebPDecodeRGBA` plus a premultiply pass (Core Graphics wants premultiplied
alpha; WebP hands back straight alpha), and a header check rejects anything over 40 MP
before a buffer is allocated. Both `VP8` and `VP8L` are handled, with or without alpha.

The vendored copy is decode-only — no encoder, no mux/demux, no CLI, 36 source files —
because nothing here writes WebP. Upstream is BSD-3-Clause (`vendor/libwebp/COPYING`).

CI proves it two ways rather than asserting it: `Tests/webp/decode_test.c` builds the
vendored sources for the runner and decodes real fixtures (one opaque, one with alpha,
plus a PNG that must be rejected), and after the iOS build a step scans the binary for
`WebPDecodeRGBA`.

Two consequences worth knowing: a transparent PNG traces as black, because JPEG has no
alpha channel; and an animated GIF traces as one still frame. Both are decided by
`UIImageJPEGRepresentation` in `RootViewController.m`.

To see what a given device actually supports:

```objc
CFShow(CGImageSourceCopyTypeIdentifiers());   /* ImageIO's own list, per OS version */
```

## Sleep, calls and interruptions

Both unlock inputs are hardware-facing and both are armed once, at lock time: the view
controller becomes first responder so shake events arrive, and a `VolumeWatcher` activates
an `AVAudioSession` so volume presses are observable. Sleeping the device undoes both — the
responder chain goes away, and iOS deactivates the audio session — which is why a screen
that was locked before sleep could not be unlocked afterwards.

On `applicationDidBecomeActive` the controller now reconciles instead of assuming:

| Situation | What happens |
|---|---|
| Still locked | Brightness re-applied, `becomeFirstResponder` re-asserted, a **fresh** `VolumeWatcher` started (the old one may observe an `MPVolumeView` the system replaced), shield re-attached on top and re-sized, toolbar pinned to alpha 0 and non-interactive, unlock guard restarted |
| Not locked | Shield removed, image gestures and toolbar interaction re-enabled, toolbar pinned to alpha 1, brightness restored, watcher stopped |
| Audio interrupted (call, alarm, sleep) | `AVAudioSessionInterruptionNotification` handling re-activates the session, re-attaches the volume view, re-observes from scratch and re-parks the volume |
| Fade interrupted mid-animation | `enterLockMode`/`exitLockMode` pin the end state in the animation's completion block, so the toolbar cannot be left visible-but-dead |
| Everything fails | Three fingers held for two seconds unlocks. Invisible, needs no hardware, and deliberately awkward |

## Architecture notes

**Mode.** `TLModeAdjust` / `TLModeLocked` in `RootViewController`. Everything
lock-related lives in `-enterLockMode` and `-exitLockMode`; the rest of the class
reads `self.mode`.

**Transform composition.** Gestures never mutate the transform incrementally.
When the first recognizer of a multi-touch gesture begins, the current transform
is captured as `sessionBaseTransform`; pan/pinch/rotation each update only their
own delta, and every change recomposes:

```
base → scale → rotation → translation      (screen-space drag, centre-pivot zoom)
```

That makes simultaneous pinching, rotating and dragging well-defined, and means
persistence is just `NSStringFromCGAffineTransform` of the final matrix. Toolbar
Rotate/Flip concatenate onto the current transform (flip goes innermost so it
mirrors the photo content, not the layout).

**Why the shield *and* disabled recognizers.** Either alone would do, but the
requirement is "no movement for any touch input", so both are applied; the shield
also swallows touches over the (hidden) toolbar area.

**Why the image is redrawn on import.** `drawInRect:` bakes in `imageOrientation`,
so Core Image, saving to disk and the aspect-fit layout all work on an upright
bitmap with a predictable scale of 1.0.

## Building on a fresh Linux machine

### 1. Dependencies (Debian / Ubuntu)

```sh
sudo apt-get update
sudo apt-get install -y git make clang perl rsync curl unzip \
    libssl-dev libxml2-dev libcurl4-openssl-dev zlib1g-dev \
    build-essential fakeroot dpkg dpkg-dev uuid-runtime
```

### 2. Theos, toolchain and ldid

```sh
export THEOS=$HOME/theos
git clone --recursive https://github.com/theos/theos.git "$THEOS"

# Downloads the Linux clang/llvm toolchain and a bundled ldid.
sudo "$THEOS/bin/install-theos"
```

Add to `~/.bashrc` (or `~/.zshrc`):

```sh
export THEOS=$HOME/theos
export PATH="$THEOS/bin:$PATH"
```

### 3. An iOS SDK with a 32-bit slice

Check what you have:

```sh
ls "$THEOS/sdks"
```

* The folder names look like `iPhoneOS13.7.sdk`. Put SDKs in `$THEOS/sdks`.
* `ARCHS = armv7 armv7s arm64` needs an **iOS 13 or earlier SDK**: Apple removed
  the 32-bit slices in the iOS 14 SDK, so `armv7`/`armv7s` objects cannot link
  against a newer one.
* Any SDK from roughly iOS 8 through iOS 13 supports a `8.0` deployment target.
* If you only have a newer SDK, build 64-bit only — every iOS 8 device that
  matters in practice (iPhone 5s and later) is arm64:

  ```sh
  make clean package ARCHS=arm64
  ```

> **Honest caveat:** I am not certain which ready-made SDK archives the Theos
> project currently publishes for Linux, or whether the SDK you download still
> contains `armv7`. Verify with `ls "$THEOS/sdks"` and, if in doubt, build for
> `arm64` only. `TARGET := iphone:clang:latest:8.0` picks the newest SDK you have;
> pin it (e.g. `iphone:clang:13.7:8.0`) for reproducible builds.

### 4. Build

```sh
cd /path/to/IOS8PAP
make clean package

# Pin the compile SDK instead of using the newest one installed:
make clean package SDK_VERSION=9.3

# The deployment target (what the app runs on) is separate and defaults to 8.0:
make clean package DEPLOYMENT_TARGET=8.0

# 64-bit only, if you have no older SDK to hand:
make clean package SDK_VERSION=latest ARCHS=arm64
```

Output: `packages/com.example.tracelock_1.0.0_iphoneos-arm.deb`

Theos runs `ldid -S` automatically to give the arm64 binary a pseudo-signature.
Without `ldid` the app installs but silently fails to launch on iOS 8.

### 5. Install on a jailbroken device

Over the network (device and host on the same Wi-Fi, OpenSSH installed on device):

```sh
export THEOS_DEVICE_IP=192.168.1.42
export THEOS_DEVICE_PORT=22          # optional, 22 is the default
make package install
```

Or by hand:

```sh
scp packages/com.example.tracelock_1.0.0_iphoneos-arm.deb root@192.168.1.42:/var/root/
ssh root@192.168.1.42 'dpkg -i /var/root/com.example.tracelock_1.0.0_iphoneos-arm.deb && killall -9 SpringBoard'
```

The app appears on the home screen as **TraceLock** (installed to
`/Applications/TraceLock.app`).

### 6. Getting an `.ipa` instead

```sh
make clean package PACKAGE_FORMAT=ipa
```

That produces `packages/com.example.tracelock_1.0.0_iphoneos-arm.ipa` with the
usual `Payload/TraceLock.app` layout. Equivalently, the staged app is left at
`.theos/_/Applications/TraceLock.app` after a build, so you can zip it yourself:

```sh
mkdir -p Payload && cp -R .theos/_/Applications/TraceLock.app Payload/
zip -qr TraceLock.ipa Payload
```

### Which steps need a jailbreak, and which need real signing

| Target | What you need |
|---|---|
| `.deb` above | **Jailbroken device.** Rootful install to `/Applications`, only an `ldid` pseudo-signature — no Apple certificate involved |
| `.ipa` above | **Jailbroken device with AppSync** (or another installer that permits unsigned/ad-hoc apps). The IPA is not signed by Apple, so a stock device will refuse it |
| Stock, non-jailbroken device | A different distribution setup entirely: Apple Developer signing identity + provisioning profile, a sandboxed build, re-signed binary, and installation via Xcode/TestFlight/MDM. Nothing in this repo produces that, and a rootful jailbreak-style app is not a drop-in for it |

## Continuous integration (manual dispatch only)

`.github/workflows/build.yml` — "Build TraceLock (iOS 8.0)" — builds a package on
GitHub Actions, and it **only runs when a human starts it**: there is no `push`,
`pull_request` or `schedule` trigger. Start it from **Actions → Build TraceLock
(iOS 8.0) → Run workflow**, or:

```sh
gh workflow run "Build TraceLock (iOS 8.0)" \
  -f sdk=iPhoneOS12.4 -f archs=all-three -f package_format=ipa
```

| Input | Options | Notes |
|---|---|---|
| `sdk` | `iPhoneOS11.4`, `iPhoneOS12.4` (default), `iPhoneOS13.7` | **compile SDK only** — what the app runs on stays 8.0 |
| `archs` | `all-three` (default), `armv7-arm64`, `arm64-only` | maps to `ARCHS` |
| `package_format` | `ipa` (default), `deb` | `ipa` = normal app package; `deb` = jailbroken-device package |
| `final_package` | boolean, default `false` | adds `FINALPACKAGE=1` |
| `use_cache` | boolean, default `true` | reuse the cached `~/theos`; uncheck to refresh toolchain/SDK |

### Two different version numbers — do not mix them up

A run is named like this:

```
runs on iOS 8.0+ · deb · all-three · built with iPhoneOS12.4
     ^^^^^^^^^^^                          ^^^^^^^^^^^^^
     what the app needs                   the tools used to make it
```

| | Meaning | Where it comes from |
|---|---|---|
| **runs on iOS 8.0** | the oldest iOS this app will launch on | the deployment target (`8.0`), baked into the binary |
| **built with iPhoneOS12.4** | the SDK: headers, stub libraries and linker used to compile | the `sdk` input |

The SDK is a *tool*, not a requirement. A newer SDK can build for 8.0 — Apple's
own Xcode does this every day — the same way a newer compiler can still produce a
binary for an older OS. The number that decides which devices can run the app is
the deployment target, and that is fixed at `8.0`.

### It is an iOS 8 build, and the job proves it

The deployment target is `8.0` in two places — `Makefile` (4th `TARGET`
component) and `Resources/Info.plist` (`MinimumOSVersion`) — and the workflow
refuses to continue if those two disagree.

After building, it does not take anyone's word for the result: it opens the
binary it just built, walks every slice's Mach-O load commands, and **fails the
job unless each slice declares a minimum iOS of 8.0**. That is the same field the
phone reads when it decides whether it can launch the app.

```
slice    min iOS  SDK      load command
armv7    8.0      12.4     LC_VERSION_MIN_IPHONEOS
armv7s   8.0      12.4     LC_VERSION_MIN_IPHONEOS
arm64    8.0      12.4     LC_BUILD_VERSION
OK: every slice declares minimum iOS 8.0
```

> **A grep of the build log would not have proved this.** Theos prints
> `==> Compiling RootViewController.m (armv7)…` and does not echo the clang
> arguments, so the `-miphoneos-version-min=8.0` flag never appears in the output.
> Reading the finished binary is the only honest check.

> **Why there is no iOS 8.x SDK:** Theos' SDK repository does not publish one —
> the oldest is `iPhoneOS9.3`. That does not matter, because the SDK only has to
> be **≥** the deployment target. The ceiling runs the other way: 32-bit slices
> (`armv7`, `armv7s`) exist up to the iOS 13.7 SDK and are gone from 14.5 onwards,
> so the workflow refuses a 32-bit build on a 14+ SDK.

What a run does:

1. confirms `Makefile` and `Info.plist` agree that the target is 8.0;
2. restores the cached Theos install (toolchain + SDK) if there is one;
3. `apt-get` the Debian build dependencies;
4. clones Theos, downloads the prebuilt Linux iOS toolchain, fetches `ldid` from
   the Procursus release (Ubuntu has no `ldid` package and Theos only resolves it
   via `PATH`), then installs the chosen SDK with `$THEOS/bin/install-sdk`;
5. validates `Resources/Info.plist` and that the icons/launch images it
   references exist;
6. `make clean package SDK_VERSION=… DEPLOYMENT_TARGET=8.0 ARCHS="…" PACKAGE_FORMAT=…`
   with the output captured to `build.log`;
7. reads the built binary's load commands and asserts every slice declares
   minimum iOS 8.0, and its fat header and asserts every requested slice exists;
8. prints `dpkg-deb --info/--contents` and the SHA-256, then uploads
   `TraceLock-iOS8-<format>-<archs>-<sdk>` containing **only the package** — no
   checksum file, no build log, and never both formats. GitHub wraps every artifact
   in a `.zip`, so a `deb` run gives you one `.deb` inside one `.zip`. A step also
   fails the run if `packages/` holds anything other than that single package.
   If the build fails, the last lines of `build.log` are pushed into the job's
   annotations, because the raw job log is not reachable from every environment.

Things worth knowing:

- A cold run downloads ~1 GB of toolchain, so the first build is slow (roughly
  5–10 minutes); cached runs take about a minute.
- No secrets are required. The default `GITHUB_TOKEN` is passed to `install-sdk`
  only to stay clear of GitHub's anonymous API rate limit.
- The artifact is a **jailbroken-device** package: a `.deb` carrying an `ldid`
  pseudo-signature, or an `.ipa` for AppSync-style installers. It is not
  App Store-signable as-is.
- If the prebuilt toolchain ever stops running on `ubuntu-latest`, pin
  `runs-on: ubuntu-22.04`.

## Where the "iOS 8" claim is documented

Apple does not publish a public table of "SDK X can build for deployment target Y".
The record lives inside each SDK, in `SDKSettings.plist`, and the CI job reads it:

```
SDK            : iphoneos12.4
minimum it can build for : 8.0
maximum it can build for : 12.4.99
we ask for               : 8.0
OK: this SDK supports deployment target 8.0 (its floor is 8.0)
```

You can check the same file yourself — it is `$THEOS/sdks/iPhoneOS12.4.sdk/SDKSettings.plist`,
and `SupportedTargets → iphoneos → MinimumDeploymentTarget` is the floor. If a future
SDK ever records a floor above 8.0, the job fails with
"This SDK cannot produce a 8.0 binary".

Supporting references:

| Claim | Reference |
|---|---|
| The deployment target is the oldest OS the app runs on | Apple, [`MinimumOSVersion`](https://developer.apple.com/documentation/bundleresources/information-property-list/minimumosversion): "the minimum version of the operating system required for the app to run" |
| A newer SDK can build for an older OS | the `SDKSettings.plist` floor above; the SDK only has to be ≥ the deployment target |
| iOS 8 support was dropped later, not earlier | [Xcode 12 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-12-release-notes): "The Xcode 12 release supports on-device debugging for iOS 9 and later" — i.e. the floor became 9.0 with the iOS 14 SDK, after 12.4 |
| Unannotated use of a newer API is a compile error here | clang's `-Wunguarded-availability` ([Clang 5 release notes](https://prereleases.llvm.org/5.0.0/rc3/tools/clang/docs/ReleaseNotes.html)) plus Theos' `-Werror` |
| The binary really declares 8.0 | `LC_VERSION_MIN_IPHONEOS` in each slice, read by the verify step |

The honest limit: these documents and checks establish that the *toolchain* and the
*binary's metadata* are iOS 8.0. They cannot establish that the app behaves correctly
once running on iOS 8 — only a device can, which is what the checklist below is for.

## Building for 32-bit devices (armv7 / armv7s)

This is the default, not an option: `ARCHS = armv7 armv7s arm64` in the Makefile,
and the workflow's default `archs` input is `all-three`.

```sh
make clean package SDK_VERSION=12.4 ARCHS="armv7 armv7s arm64" DEPLOYMENT_TARGET=8.0
```

**Which SDKs actually produce a 32-bit build**, measured on the Linux toolchain,
not taken from a table:

| SDK | 32-bit slices | Result on the Linux toolchain |
|---|---|---|
| `iPhoneOS9.3` | in the SDK | **fails to link**: `ld: file not found: /usr/lib/system/liblaunch.dylib for architecture armv7` (the 9.3 SDK's stub set is incomplete for this linker) |
| `iPhoneOS10.3` | in the SDK | **fails to link**: undefined Objective-C symbols for `armv7s` |
| `iPhoneOS11.4` | yes | offered; not yet run in this repo |
| `iPhoneOS12.4` | yes | **verified** — `armv7`, `armv7s`, `arm64`, all declaring minimum iOS 8.0 |
| `iPhoneOS13.7` | yes | offered; not yet run in this repo |
| `iPhoneOS14.5` and newer | **no** | arm64 only; the workflow refuses these for 32-bit builds |

That is why the default is `iPhoneOS12.4`: it is the oldest SDK offered here that
is known to link all three slices, so it stays closest to the iOS 8 era. 9.3 and
10.3 are no longer in the input list — offering a choice that cannot build would
just waste a run.

There is **no iOS 8.x SDK** in Theos' SDK repository; 9.3 is the oldest. It would
not help anyway: an SDK only has to be **≥** the deployment target, and the
finished binary still declares 8.0.

The workflow proves the 32-bit claim rather than trusting `ARCHS`: it reads the
Mach-O slices out of the binary it just built and **fails if a requested slice is
missing**, e.g.

```
slices found   : arm64
slices expected: armv7 armv7s arm64
::error::missing architecture slice(s): armv7, armv7s -- 32-bit slices need an SDK
of 13.7 or older and ARCHS that includes armv7/armv7s
```

## Test checklist

Adjust mode

- [ ] Launch with no saved photo → bundled line art appears, empty-state text is hidden.
- [ ] Open → pick a photo → it appears aspect-fit, upright, and the save file `Documents/tracelock-photo.jpg` exists.
- [ ] Drag with one finger; pinch with two; rotate with two. All three can be combined without the image jumping.
- [ ] Rotate 90° on a landscape photo in portrait → the photo is scaled down so it still fits on screen.
- [ ] Flip H and Flip V mirror the photo content; Reset returns transform, brightness, contrast and opacity to defaults.
- [ ] Brightness, contrast and opacity sliders respond while dragging and do not stutter badly (check on the slowest device you have).
- [ ] Rotate the device in Adjust mode → UI and photo re-layout; the photo keeps its transform.
- [ ] Kill and relaunch → same photo and same transform come back.

Locked mode

- [ ] **Lock, then drag:** nothing moves, not by a pixel. Try two fingers, palm, and dragging from the very edge.
- [ ] **Lock, then pinch:** nothing scales.
- [ ] **Lock, then rotate:** the image does not rotate. Also rotate the physical device: the interface stays in the orientation it was locked in, and the picture does not re-layout.
- [ ] **Palm rest:** resting a palm on the screen in Adjust mode does not cause surprise panning (pan is capped at two touches); while locked nothing reacts at all.
- [ ] **Edge swipes:** swipe down from the top and up from the bottom. With the status bar hidden the first top swipe should usually only reveal a grabber — this is iOS behaviour, not something the app can block (see limits).
- [ ] Toolbar and status bar are gone; screen stays at maximum brightness; screen does **not** dim or auto-lock over 5 minutes of no input.
- [ ] Unlock within the first 1.5 s does nothing (guard).
- [ ] **Shake unlock** works after the guard window.
- [ ] **Volume unlock at min and at max volume:** because the volume is parked at ~0.5 when locking, both "up" and "down" unlock. Then press volume up repeatedly to the top while locked and confirm that a further up-press does nothing (documented limit), while a down-press still unlocks.
- [ ] After unlock, brightness returns to exactly what it was, and the volume is back to its pre-lock value.
- [ ] Lock → press Home → return: brightness is restored while backgrounded and re-applied at full when you return to the still-locked app.
- [ ] Lock → terminate the app from the switcher: screen brightness is not left at 100%.
- [ ] Help → Done shows the Guided Access steps.

## Known limits (by design — not worked around)

- **Home and Sleep/Wake cannot be intercepted** by an app on iOS 8.
- **Notification Center and Control Center edge swipes cannot be fully blocked.**
  With the status bar hidden, the first downward swipe usually just reveals the
  grabber rather than opening Notification Center, but the second opens it.
- **iPad four/five-finger multitasking gestures** belong to the system and cannot
  be disabled by an app.
- **Volume unlock needs a volume change.** The watcher parks the system volume at
  ~0.5 on lock so both directions work, but if the volume is driven to an end
  stop while locked, further presses in that direction are silent no-ops. The
  other button, or a shake, still unlocks.
- **True touch lock requires Guided Access.** Shake and volume presses are
  hardware-level inputs; only Guided Access (Settings → General → Accessibility →
  Guided Access, triple-click Home, turn Touch off) removes them. The app
  explains this in its Help screen and does not try to enable it programmatically.
- **Auto-Brightness** (Settings → Display & Brightness) can pull the panel back
  down after the app sets it to maximum. If you see the screen darken while
  locked, turn Auto-Brightness off.
- **Palm rejection is heuristic only** (pan is capped at two touches). iOS 8
  gives apps no touch-radius data, so a large single contact still counts as a
  finger in Adjust mode. Locked mode ignores everything regardless.
- **Saved state is the transform and the photo**, not slider positions; opacity,
  brightness and contrast reset to defaults on relaunch.

## Unverified APIs / assumptions

Everything else in the project uses APIs that have existed since iOS 5–8, but I
have not been able to run this on hardware in this environment, and these points
are worth verifying on your device:

1. **`UIScreen.brightness` writes** (`< iOS 8` okay) — normally authoritative, but
   some jailbreak tweaks / brightness daemons manage the panel themselves and may
   override the value or re-dim later.
2. **`MPVolumeView`'s internal `UISlider`** — locating it by walking subviews
   relies on the private `MPVolumeSlider` class. This is a widely used trick and
   is *not* a private API call, but it is internal view structure that could
   change; the code degrades gracefully (volume parking is skipped, unlock-by-
   volume then only works away from an end stop).
3. **KVO on `AVAudioSession.outputVolume`** — fires only while the session is
   active on iOS 8; on some firmware it is unreliable unless audio is actually
   playing. The watcher also observes the MPVolumeSlider's `value` as a second
   source, and shake remains the always-available fallback.
4. **`self.interfaceOrientation`** is deprecated as of iOS 8 (still functional).
   It is read once, at the moment of locking, to build the frozen orientation
   mask.
5. **`+[UIViewController attemptRotationToDeviceOrientation]`** with a bare
   (non-navigation, non-tab) root controller: expected to apply the frozen mask
   immediately, but the exact timing on iOS 8 is worth a check — if the freeze is
   late, add `- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation`.
6. **Shake delivery** requires the view controller to be first responder, which
   it is made on lock. If a modal (photo picker, alert, Help) were up at the same
   time, motion events would go elsewhere — the app never locks in that state.
7. **`armv7s` slices** need an iOS SDK that still ships them (≤ iOS 13); with a
   newer SDK only, build `ARCHS=arm64`.
8. **Core Image performance** on the oldest supported hardware (iPhone 4S) —
   sliders are coalesced to one render per 30 ms, but this has not been measured
   on device.

## Deviations from the brief (deliberate)

- The toolbar has a **Help** button so the Guided Access screen is reachable; the
  brief's toolbar list has no entry point for it.
- "Brightness/Contrast slider" is implemented as **two sliders** (brightness and
  contrast) next to opacity, which is clearer than one combined control.
- **No bundled photos.** A fresh install opens on the empty state ("Tap Open to
  choose a photo") and nothing else; the app ships only its icon and nine flat
  launch images.
- `INSTALL_PATH` is `/Applications` (rootful jailbreak layout), matching the
  `.deb` instructions above.
