# Making an iOS 8 app (Theos + Linux + GitHub Actions)

A working reference, distilled from how TraceLock in this repository was actually
built — including the errors that cost real time. Use it as a template for the next
app; every command here has been run.

---

## 0. Get this one idea right first: SDK ≠ deployment target

Two numbers appear everywhere and they mean opposite things.

| | Question it answers | Where it lives |
|---|---|---|
| **Deployment target** (`8.0`) | What is the *oldest* iOS that can run this app? | 4th component of `TARGET` in the `Makefile`, plus `MinimumOSVersion` in `Info.plist` |
| **Compile SDK** (`iPhoneOS12.4`) | Which headers, stub libraries and linker *make* the app? | `SDK_VERSION` in the `Makefile`, `$THEOS/sdks/` on disk |

A newer SDK builds for an older OS every day; that is what an SDK is for. The number
that decides whether a phone accepts the app is the **deployment target**, and it is
baked into the binary as `LC_VERSION_MIN_IPHONEOS`.

Apple's own record of which deployment targets an SDK will produce is inside the SDK:

```sh
python3 - <<'PY'
import os, plistlib
path = os.path.expanduser('~/theos/sdks/iPhoneOS12.4.sdk/SDKSettings.plist')
target = plistlib.load(open(path, 'rb'))['SupportedTargets']['iphoneos']
print('floor   :', target['MinimumDeploymentTarget'])
print('ceiling :', target['MaximumDeploymentTarget'])
print('allowed :', target['ValidDeploymentTargets'])
PY
```

For the 12.4 SDK that prints a floor of `8.0` and a list starting at `8.0`. Support for
iOS 8 was dropped later, with the iOS 14 SDK (see Apple's Xcode 12 release notes:
"supports on-device debugging for iOS 9 and later").

**There is no iOS 8.x SDK on Earth** in the Theos SDK repository — the oldest published
is `iPhoneOS9.3` — and it would not help: an SDK only has to be ≥ the deployment target.

---

## 1. Prerequisites (Debian/Ubuntu)

```sh
sudo apt-get install -y --no-install-recommends \
  build-essential fakeroot rsync curl perl zip git libtinfo6 \
  xz-utils dpkg dpkg-dev uuid-runtime \
  libssl-dev libxml2-dev libcurl4-openssl-dev

git clone --recursive --depth 1 https://github.com/theos/theos.git ~/theos

curl -sSL --retry 3 \
  "https://github.com/L1ghtmann/llvm-project/releases/latest/download/iOSToolchain-$(uname -m).tar.xz" \
  | tar -xJ -C ~/theos/toolchain

# Ubuntu has no ldid package and the Linux Theos installer does not provide one,
# yet Theos invokes `ldid` from PATH to pseudo-sign. Fetch the Procursus build.
curl -sSL -o ~/theos/bin/ldid \
  "https://github.com/ProcursusTeam/ldid/releases/latest/download/ldid_linux_$(uname -m)"
chmod +x ~/theos/bin/ldid

~/theos/bin/install-sdk iPhoneOS12.4     # exits non-zero if already installed
```

Then export the two paths every build needs:

```sh
export THEOS="$HOME/theos"
export PATH="$THEOS/bin:$THEOS/toolchain/linux/iphone/bin:$PATH"
```

**Which SDK to install.** 9.3 and 10.3 ship 32-bit slices but cannot *link* them with the
Linux toolchain (see §9). `iPhoneOS12.4` is the oldest one that links `armv7`, `armv7s`
and `arm64` here, and 13.7 is the last that still carries 32-bit slices at all.

---

## 2. Project skeleton

```
MyApp/
├── Makefile                 Theos build description
├── control                  Debian package metadata (needed for .deb, harmless for .ipa)
├── main.m                   UIApplicationMain
├── AppDelegate.h / .m       window + root view controller
├── RootViewController.h/.m  the actual UI
├── Resources/
│   ├── Info.plist           bundle id, icons, orientations, usage strings
│   ├── Icon*.png            app icon in every size
│   └── Default*.png         launch images (no storyboard; may be flat colour)
└── .github/workflows/build.yml
```

`main.m` is always this:

```objc
#import <UIKit/UIKit.h>
#import "AppDelegate.h"

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
```

### The Makefile, annotated

```make
SDK_VERSION ?= latest        # compile SDK; pin it (CI pins 12.4)
DEPLOYMENT_TARGET ?= 8.0     # what the app RUNS on — this is the iOS 8 promise

TARGET := iphone:clang:$(SDK_VERSION):$(DEPLOYMENT_TARGET)

# 32-bit slices need an SDK ≤ 13.7; Apple removed them from the iOS 14 SDK.
ARCHS = armv7 armv7s arm64

INSTALL_TARGET_PROCESSES = MyApp

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = MyApp
MyApp_FILES = main.m AppDelegate.m RootViewController.m

MyApp_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore
MyApp_CFLAGS = -fobjc-arc
MyApp_INSTALL_PATH = /Applications
MyApp_RESOURCE_DIRS = Resources        # contents are copied flat into MyApp.app

# Mechanical iOS 8 guard: reject any API newer than the deployment target that is
# not wrapped in an availability check. Theos already passes -Werror.
ADDITIONAL_OBJCFLAGS += -Wunguarded-availability

include $(THEOS_MAKE_PATH)/application.mk
```

`ADDITIONAL_OBJCFLAGS` and `ADDITIONAL_CFLAGS` are honoured by Theos (`ALL_OBJCFLAGS`
in `makefiles/instance/rules.mk`); `$(name)_OBJCFLAGS` and `$(name)_CFLAGS` are the
per-target equivalents.

### control

```
Package: com.example.myapp
Name: MyApp
Version: 1.0.0
Architecture: iphoneos-arm
Description: One line about the app.
Homepage: https://example.com
Maintainer: you <you@example.com>
Author: you <you@example.com>
Section: Applications
Depends: firmware (>= 8.0)
```

---

## 3. `Resources/Info.plist` for iOS 8

Minimum keys that matter:

| Key | Value | Why |
|---|---|---|
| `MinimumOSVersion` | `8.0` | must agree with `DEPLOYMENT_TARGET` |
| `UIDeviceFamily` | `[1, 2]` | iPhone + iPad |
| `UIRequiredDeviceCapabilities` | `[armv7]` | keeps it installable on 32-bit hardware |
| `UISupportedInterfaceOrientations` | all four | orientation is frozen at runtime instead |
| `UIStatusBarStyle` / `UIViewControllerBasedStatusBarAppearance` | `UIStatusBarStyleLightContent` / `NO` | |
| `CFBundleIcons` / `CFBundleIcons~ipad` | `Icon`, `Icon-72`, `Icon-Small`, … | only the names; files live in `Resources/` |
| launch images (`Default.png`, `Default@2x.png`, `Default-568h@2x.png`, …) | any image | iOS 8 launches from images, not a storyboard. **Skipping them is not an option:** with no launch image iOS 8 assumes a 320×480 screen and letterboxes the app. Flat-colour files of the right sizes cost a few hundred bytes each |
| `NSPhotoLibraryUsageDescription` | a sentence | required from iOS 8 when touching the photo library |

**No `UIMainStoryboardFile`, no `NSMainNibFile`** — this project is programmatic UIKit
only. No storyboards, no XIBs, no Swift.

Icon and launch-image file names must match between `Info.plist` and `Resources/`;
CI checks exactly that (`Validate bundle metadata`) and fails on a missing file.

**Assets.** This project ships no photography and no generated imagery. Every icon and
launch image is drawn by `tools/make-assets.sh` from ImageMagick primitives, and the
README picture is drawn by `tools/make-preview.sh`. Editing a shape means editing one
line of a shell script, and the result is reproducible and license-free. If you do need
a test photo inside the app, use one with a clear licence (public domain or CC0) and
record where it came from — do not drop in an unattributed image.

---

## 4. Build

```sh
make clean package \
  SDK_VERSION=12.4 \
  DEPLOYMENT_TARGET=8.0 \
  ARCHS="armv7 armv7s arm64" \
  PACKAGE_FORMAT=ipa
```

`PACKAGE_FORMAT=deb` produces the jailbroken-device package instead; `ipa` produces
`Payload/MyApp.app` in a `.ipa`. Output lands in `packages/`, build products in
`.theos/obj/debug/<arch>/`.

Log something for the record while you build:

```sh
make clean package SDK_VERSION=12.4 DEPLOYMENT_TARGET=8.0 \
  ARCHS="armv7 armv7s arm64" PACKAGE_FORMAT=ipa 2>&1 | tee build.log
```

---

## 5. Prove it is really an iOS 8 build

Four separate claims, four separate checks. Do not substitute one for another.

**a) The SDK is willing to build for 8.0** — `SDKSettings.plist` (§0).

**b) The binary says 8.0.** The number the device checks:

Save the reader below as `read_min_ios.py` and run it on the executable inside the app
bundle (`.theos/obj/debug/all-three/MyApp.app/MyApp`, or `Payload/MyApp.app/MyApp` from
the `.ipa`). It handles fat and thin Mach-O, and both `LC_VERSION_MIN_IPHONEOS` and
`LC_BUILD_VERSION`:

```python
import struct, sys, pathlib

data = pathlib.Path(sys.argv[1]).read_bytes()
def images(d):
    magic = struct.unpack('>I', d[:4])[0]
    if magic in (0xCAFEBABE, 0xCAFEBABF):
        n = struct.unpack('>I', d[4:8])[0]
        step = 32 if magic == 0xCAFEBABF else 20
        for i in range(n):
            rec = 8 + i * step
            off = struct.unpack('>Q' if step == 32 else '>I',
                                d[rec+8:rec+(16 if step == 32 else 12)])[0]
            yield off
    else:
        yield 0

for start in images(data):
    magic = struct.unpack('<I', data[start:start+4])[0]
    ncmds, size = struct.unpack('<II', data[start+16:start+24])
    off = start + (32 if magic == 0xFEEDFACF else 28)
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack('<II', data[off:off+8])
        if cmd == 0x25:                                   # LC_VERSION_MIN_IPHONEOS
            version = struct.unpack('<I', data[off+8:off+12])[0]
            print('min iOS %d.%d' % (version >> 16, (version >> 8) & 0xFF))
        elif cmd == 0x32:                                 # LC_BUILD_VERSION
            platform, minos = struct.unpack('<II', data[off+8:off+16])
            if platform == 2:
                print('min iOS %d.%d' % (minos >> 16, (minos >> 8) & 0xFF))
        off += cmdsize
```

**c) The 32-bit slices exist** — read the fat header rather than trusting `ARCHS`
(§7 has a table of what each SDK actually manages).

**d) No newer API slipped in** — compile with `-Wunguarded-availability` and `-Werror`
(§6), and confirm the flag really bites with two probes:

```sh
CC="$THEOS/toolchain/linux/iphone/bin/clang"
SYSROOT="$THEOS/sdks/iPhoneOS12.4.sdk"
FLAGS=(-target armv7-apple-ios8.0 -isysroot "$SYSROOT" -F "$SYSROOT/System/Library/Frameworks"
       -fsyntax-only -Wunguarded-availability -Werror)
printf '#import <UIKit/UIKit.h>\nvoid p(void){ (void)[UIAlertController class]; }\n' > ok.m
printf '#import <UIKit/UIKit.h>\nvoid p(void){ (void)[[UIStackView alloc] init]; }\n' > bad.m
"$CC" "${FLAGS[@]}" ok.m  && echo "iOS 8 API OK"
"$CC" "${FLAGS[@]}" bad.m || echo "iOS 9 API rejected (guard works)"
```

> **Do not try to prove it by grepping the build log for `-miphoneos-version-min=8.0`.**
> Theos prints `==> Compiling RootViewController.m (armv7)…` and never echoes the clang
> arguments, so that grep fails on a perfectly good build. This exact mistake shipped
> here once and failed a correct build.

What none of this proves: that the UI behaves on a real device. That needs hardware.

---

## 6. Writing code that stays on iOS 8

Use `-Wunguarded-availability`; it converts "I think this API is old enough" into a
compile error. Then:

| Do | Don't |
|---|---|
| `UIAlertController` (8.0) | `UIAlertView` (deprecated), `UIScene`/`SceneDelegate` |
| `topLayoutGuide` | `safeAreaLayoutGuide` / `safeAreaInsets` |
| explicit colours | dynamic/system colours, `UIUserInterfaceStyle` (Dark Mode) |
| plain `UIView` + `NSLayoutConstraint` | `UIStackView` (9.0) |
| `UIImagePickerController` | `PHPickerViewController` (14) |
| `[[UIApplication sharedApplication] statusBarOrientation]` via a helper | `self.interfaceOrientation` (deprecated in 8.0) |

Deprecated-but-working properties need a local silencer, not a different API:

```objc
- (UIInterfaceOrientation)currentInterfaceOrientation {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [[UIApplication sharedApplication] statusBarOrientation];
#pragma clang diagnostic pop
}
```

Do not fight deprecation warnings by removing `-Werror`; the warning is usually right.
(This project's first real compile errors were exactly these two: a
`supportedInterfaceOrientations` declared as `NSUInteger` instead of
`UIInterfaceOrientationMask`, and `self.interfaceOrientation`.)

Platform limits worth designing *around* rather than hacking: you cannot trigger Guided
Access programmatically, cannot swallow the Home/Sleep buttons, and cannot block the
Notification Center / Control Center edge swipes. Document them in-app instead.

---

## 7. Package it

| Format | Contents | Who can install it |
|---|---|---|
| `.ipa` | `Payload/MyApp.app/` (executable + `Info.plist` + resources) | a jailbroken device / AppSync-style installer; a stock device only after re-signing with an Apple certificate + provisioning profile containing its UDID |
| `.deb` | `Applications/MyApp.app/` + `DEBIAN/control` | jailbroken device, `dpkg -i` over SSH, then respring |

Both are `ldid`-signed (ad-hoc), which is why a stock iPhone refuses them.

Keep the artifact to the one file you wanted — a checksum or a log next to it just
confuses the download. GitHub always wraps artifacts in a `.zip`.

---

## 8. CI: build it the same way every time

`.github/workflows/build.yml` in this repo is the template. Design notes:

- **`workflow_dispatch` only.** A build that only runs when a human asks cannot
  surprise you on a random push.
- **Inputs, not edits**: `sdk`, `archs`, `package_format`, `final_package`, `use_cache`.
- **Cache `~/theos`** keyed by SDK, or every run re-downloads ~1 GB of toolchain.
- **Check the project agrees with the run** before compiling (`Makefile` vs `Info.plist`
  deployment target, availability flag present).
- **Verify the output, not the intention** (§5) and fail the job on a mismatch.
- **Surface failures readably.** Raw job logs are served from blob storage that some
  environments cannot reach, so the workflow also pushes the tail of `build.log` into
  the job's annotations, and prints per-slice results as `::notice::` lines:
  ```
  ::notice title=slice armv7::minimum iOS 8.0, built with the 12.4 SDK (LC_VERSION_MIN_IPHONEOS)
  ```
  Annotations come back through `api.github.com`, which is reachable from anywhere.

A green run on this repo prints, in the job's annotations:

```
slice armv7s — minimum iOS 8.0, built with the 12.4 SDK (LC_VERSION_MIN_IPHONEOS)
This is an iOS 8.0 build — slices armv7 armv7s arm64 …
Apple says this SDK can build for iOS 8.0 — iphoneos12.4 allows deployment targets 8.0 to 12.4.99
```

---

## 9. Error catalogue (all of these happened here)

| Symptom | Cause | Fix |
|---|---|---|
| `ld: file not found: /usr/lib/system/liblaunch.dylib for architecture armv7` | the 9.3 SDK's stub set is incomplete for the Linux linker | use `iPhoneOS12.4` or newer-but-≤13.7 |
| `undefined symbols ... for architecture armv7s` with the 10.3 SDK | same family of gap, armv7s stubs | use 12.4 |
| `error: conflicting return type in implementation of 'supportedInterfaceOrientations': 'UIInterfaceOrientationMask' vs 'NSUInteger'` | wrong return type | return `UIInterfaceOrientationMask` |
| `error: 'interfaceOrientation' is deprecated: first deprecated in iOS 8.0` (+ `-Werror`) | UIViewController property is gone from 8.0 | read `statusBarOrientation` in a helper with the pragma from §6 |
| `dpkg-deb: error: tar subprocess was killed by signal (Broken pipe)` | `dpkg-deb --contents \| head` under `set -o pipefail` | read the listing into a variable, then slice it |
| job fails at "verify the deployment target" on a good build | grepping `build.log` for `-miphoneos-version-min` — Theos never prints it | read `LC_VERSION_MIN_IPHONEOS` from the binary instead |
| `-Wunguarded-availability` never fires | flag not applied (wrong variable, or not passed) | `ADDITIONAL_OBJCFLAGS += -Wunguarded-availability`, then prove it with the two probes in §5d |
| `install-sdk` exits non-zero | the SDK directory already exists | guard with `[ ! -d "$THEOS/sdks/$SDK.sdk" ]` |
| arm64-only output despite `ARCHS` | SDK ≥ 14.5 has no 32-bit slices | use an SDK ≤ 13.7 |

---

## 10. New app checklist

1. Copy the skeleton from §2; rename the target in `Makefile`, `control`, `Info.plist`.
2. Set `DEPLOYMENT_TARGET ?= 8.0` and `MinimumOSVersion` `8.0` — and mean it.
3. Add `ADDITIONAL_OBJCFLAGS += -Wunguarded-availability`.
4. Write the UI with iOS 8 APIs only (§6); check the deprecation pragma pattern.
5. `make clean package SDK_VERSION=12.4 ARCHS="armv7 armv7s arm64" PACKAGE_FORMAT=ipa`.
6. Verify all four claims in §5 against the artifact.
7. Run the CI workflow once with defaults, read the annotations, confirm green.
8. Download the `.ipa`, install on a real iOS 8 device, and walk the in-app checklist.
9. Only after step 8 succeeds, say "it works on iOS 8".

## Bundling a third-party C library (the WebP case)

iOS 8 cannot decode WebP; iOS 14 was the first to do it. If an app needs it anyway, the
library has to travel with the app. This is how TraceLock does it, and the steps are the
same for any C dependency:

1. **Vendor decode-only sources.** Only the parts used are copied in: libwebp's `dec`,
   `dsp`, `utils` and the four `enc` headers `dsp/lossless.h` needs by include. No
   encoder, no mux/demux, no CLI. 36 files instead of a few hundred.
2. **Add them to the target.** `$(wildcard vendor/libwebp/src/dec/*.c)` and friends in
   `<instance>_FILES`. Theos compiles C sources per architecture and links them like any
   other file, so `armv7`, `armv7s` and `arm64` are handled by the existing `ARCHS` line —
   no fat `.a`, no `lipo`, no per-arch build step.
3. **Fix the warning flags, not the code.** Theos sets `-Wall -Werror` globally, and C
   sources receive only `<instance>_CFLAGS` (not `_CCFLAGS`), so per-language quieting is
   not possible. `-Wno-error` in `<instance>_CFLAGS` lets old C compile, and
   `<instance>_OBJCFLAGS = -Werror=unguarded-availability` restores the iOS 8 guard, since
   instance flags come last on the command line.
4. **Keep SIMD files that are optional at build time.** `*_sse2.c`, `*_neon.c`,
   `*_mips*.c` self-guard on `WEBP_USE_*`; a generic file calls the NEON init when
   `__ARM_NEON` is defined, so dropping `*_neon.c` breaks the link on ARM and nowhere
   else. Host CI builds must undefine `__SSE2__` etc. (`-U__SSE2__`) to stay portable.
5. **Prove it with a real file.** A host build of the same sources plus a committed
   fixture, run in CI, catches a missing source file or a bad fixture. Then scan the
   built binary for a decoder symbol to prove it was actually linked.
6. **Respect the licence.** libwebp is BSD-3-Clause; `COPYING` and `PATENTS` ship next to
   the sources.

The one thing this cannot replace: an entry point. The photo library never offers a
format the system cannot read, so the file has to arrive from another app — "Open in"
via `CFBundleDocumentTypes` (plus a `UTImportedTypeDeclarations` entry so iOS recognises
`.webp`), then `application:openURL:options:` and its iOS 8 counterpart.

## Localising without Xcode

No storyboards and no Xcode means localisation is just files and a macro:

1. **Wrap every user-visible literal** in `NSLocalizedString(@"English text", nil)`. Using
   the English sentence as the key means a missing translation degrades to English
   instead of showing `TOOLBAR_LOCK`.
2. **`Resources/<locale>.lproj/Localizable.strings`** — `en`, `ja`, `ko`, `zh-Hans`,
   `zh-Hant`. Theos copies `Resources/` into the bundle, subdirectories included, so the
   `.lproj` folders land where `CFBundle` looks for them.
3. **`InfoPlist.strings`** in each `.lproj` for `NSPhotoLibraryUsageDescription`: the
   permission prompt is read per language, and it silently falls back to English if the
   key is missing.
4. **Author the `.strings` as XML property lists.** iOS reads them like any `.strings`,
   and it makes them verifiable on Linux with Python's `plistlib` — no `plutil`, no Mac,
   no binary blobs in git.
5. **Check it mechanically.** `Tests/l10n/check_strings.py` compares every locale against
   `en.lproj` and against the keys actually used in the sources, then CI reopens the
   built `TraceLock.app` and asserts each `.lproj` is present and parses.
6. **Translate the layout risk, not just the words.** CJK labels are wide: the toolbar is
   a horizontal `UIScrollView` for that reason, and the Help screen uses
   `sizeThatFits:` per label instead of fixed heights.
