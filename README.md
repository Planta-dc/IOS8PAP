# TraceLock

A screen-to-paper tracing lightbox for **iOS 8.0 and later**, written in
Objective-C with programmatic UIKit (no storyboards, no XIBs, no Swift) and built
with [Theos](https://theos.dev) on Linux.

Open a photo, position it (drag, pinch, rotate, flip), then tap **Lock**. The
screen jumps to maximum brightness, hides its controls, stops responding to
touch, and you lay a sheet of paper on the glass and trace what shows through.
Because the image cannot move while locked, tracing stays aligned.

## What it does

| Feature | Behaviour |
|---|---|
| Open | `UIImagePickerController` photo library; the image is normalised (EXIF orientation baked in) and downscaled to ≤2400 px before use |
| Move / zoom / rotate | `UIPanGestureRecognizer` (1–2 fingers), `UIPinchGestureRecognizer` and `UIRotationGestureRecognizer`, all recognised simultaneously and composed into one `CGAffineTransform` |
| Toolbar | Open, Rotate 90°, Flip H, Flip V, Reset, Help, Lock, plus Brightness / Contrast / Opacity sliders |
| Brightness & contrast | `CIColorControls` through a shared `CIContext`, re-rendered at most every 30 ms while a slider moves |
| Lock | Disables every gesture recognizer, installs a full-screen `TouchShieldView`, saves the screen brightness and sets it to 1.0, disables the idle timer, hides toolbar + status bar, freezes the interface orientation |
| Unlock | Shake, or a hardware volume press. Both ignored for the first 1.5 s after locking. Saved brightness and volume are restored |
| Persistence | Transform (`NSStringFromCGAffineTransform`), image path in `NSUserDefaults`; the photo itself is written to `Documents/tracelock-photo.jpg` |
| Safe brightness | Restored on unlock, on `applicationWillResignActive`, `applicationDidEnterBackground`, `applicationWillTerminate` (and re-applied on `applicationDidBecomeActive` if still locked) |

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
├── Resources/
│   ├── Info.plist                Bundle id, icons, orientations, usage strings
│   ├── Icon*.png                 App icon, 15 sizes (57…180)
│   ├── Default*.png              Launch images, 9 sizes (no storyboard)
│   └── Images/demo.jpg           Built-in line-art demo photo
├── tools/
│   ├── make-assets.sh            Regenerates icons, launch images, demo photo
│   └── art/                      Artwork masters (not tracked, ~27 MB)
├── .github/workflows/build.yml   Manual-dispatch CI: builds a .deb/.ipa
└── README.md
```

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
  -f sdk=iPhoneOS9.3 -f archs=all-three -f package_format=deb
```

| Input | Options | Notes |
|---|---|---|
| `sdk` | `iPhoneOS9.3` (default), `10.3`, `11.4`, `12.4`, `13.7` | **compile SDK only** — the deployment target stays 8.0 |
| `archs` | `all-three` (default), `armv7-arm64`, `arm64-only` | maps to `ARCHS` |
| `package_format` | `deb` (default), `ipa` | passed to `make package` |
| `final_package` | boolean, default `false` | adds `FINALPACKAGE=1` |
| `use_cache` | boolean, default `true` | reuse the cached `~/theos`; uncheck to refresh toolchain/SDK |

### It is an iOS 8 build, and the job proves it

The deployment target is `8.0` in two places — `Makefile` (4th `TARGET`
component) and `Resources/Info.plist` (`MinimumOSVersion`) — and the workflow
refuses to continue if those two disagree. After compiling, it greps the captured
`build.log` and **fails the job unless every compile/link unit was given
`-miphoneos-version-min=8.0`**, and unless no other deployment target appears. The
log is uploaded with the package so the claim is auditable, and the Mach-O
`LC_VERSION_MIN_IPHONEOS` load command is printed as a best-effort cross-check.

> **Why the default SDK is 9.3, not 8.x:** Theos' SDK repository does not publish
> an iOS 8.x SDK — the oldest is `iPhoneOS9.3`. That is fine: the SDK is the
> header/ABI set you compile against, while the deployment target is the OS the
> binary declares it needs. Compiling against 9.3 with
> `-miphoneos-version-min=8.0` produces an app that runs on iOS 8.0. The SDK only
> has to be **≥** the deployment target. The ceiling is the other way round:
> 32-bit slices (`armv7`, `armv7s`) exist up to the iOS 13.7 SDK and are gone from
> 14.5 onwards, which is why the workflow refuses a 32-bit build on a 14+ SDK.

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
7. asserts the log contains only `-miphoneos-version-min=8.0`;
8. prints `dpkg-deb --info/--contents`, writes SHA-256 sums, uploads
   `TraceLock-iOS8-<format>-<archs>-<sdk>` (package + log, 14 days) and writes a
   step summary.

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

## Building for 32-bit devices (armv7 / armv7s)

This is the default, not an option: `ARCHS = armv7 armv7s arm64` in the Makefile,
and the workflow's default `archs` input is `all-three`.

```sh
make clean package SDK_VERSION=9.3 ARCHS="armv7 armv7s arm64" DEPLOYMENT_TARGET=8.0
```

**Which SDKs still ship 32-bit slices** (this is the SDK ceiling, not the
deployment target):

| SDK | armv7 / armv7s | Notes |
|---|---|---|
| `iPhoneOS9.3` | yes | oldest SDK Theos publishes — **default** |
| `iPhoneOS10.3` | yes | |
| `iPhoneOS11.4` | yes | |
| `iPhoneOS12.4` | yes | |
| `iPhoneOS13.7` | yes | last SDK with 32-bit slices |
| `iPhoneOS14.5` and newer | **no** | arm64 only; the workflow refuses these for 32-bit builds |

There is **no iOS 8.x SDK** in Theos' SDK repository — 9.3 is the oldest. That is
fine for an iOS 8 app: compile against 9.3, declare a deployment target of 8.0.
An SDK only has to be **≥** the deployment target.

The workflow proves the 32-bit claim rather than trusting `ARCHS`: it reads the
Mach-O slices out of the binary it just built and **fails if a requested slice is
missing**, e.g.

```
slices found   : arm64
slices expected: armv7 armv7s arm64
::error::missing architecture slice(s): armv7, armv7s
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
- A **bundled line-art demo photo** is shown when nothing is saved yet, so a
  fresh install has something worth tracing. It is replaced by the first photo
  you open.
- `INSTALL_PATH` is `/Applications` (rootful jailbreak layout), matching the
  `.deb` instructions above.
