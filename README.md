# IOS8PAP

A pinch-to-zoom photo viewer for iOS 8, written in Objective-C with programmatic
UIKit (no storyboards, no Swift, no Auto Layout nibs). Built with [Theos](https://theos.dev)
and packaged as an IPA for jailbroken devices.

## What it does

- Full-screen gallery with a horizontally paging scroll view, one image per page.
- Pinch to zoom (fitted scale up to a 4x ceiling, roughly 1:1 pixels at the top),
  double-tap to zoom in on the tapped point, double-tap again to fit.
- Caption strip with the image name, an "N of M" counter, and a `UIPageControl`
  you can also tap to jump between pages.
- `Photos` opens the system photo picker (`UIImagePickerController`) and appends
  whatever you choose to the gallery.
- Ships with three sample photos so it shows something on first launch; if the
  bundled images are missing the app still starts and shows an empty state.
- Rotates with the device and re-fits the image to the new bounds.

## Project layout

```
Makefile                 Theos application build (IPA packaging, armv7 + arm64)
control                  Debian control file (package name/version metadata)
main.m                   UIApplicationMain entry point
AppDelegate.h/.m         Window + root view controller setup
RootViewController.h/.m  Gallery: paging, captions, page control, photo import
ZoomingScrollView.h/.m   One zoomable image page (pinch + double-tap zoom)
Resources/Info.plist     App bundle Info.plist
Resources/Icon*.png      App icon, all sizes iOS 8 asks for
Resources/Default*.png   Launch images (without these iOS letterboxes the app)
Resources/Images/*.jpg   Bundled sample photos
tools/make-assets.sh     Regenerates the icons, launch images and sample photos
```

Theos copies the *contents* of `Resources/` into the `.app` bundle, which is why
the icons and launch images sit at the bundle root and the photos are read from
`App.app/Images/`.

## Build an IPA on Linux

1. Set up Theos, its Linux cross-compilation toolchain, and an iOS SDK.
2. Change `CFBundleIdentifier` in `Resources/Info.plist` to a unique identifier,
   and keep the `Package` field in `control` consistent with it.
3. From the project directory, run:

   ```sh
   make clean package
   ```

The output is under `packages/` with the usual `Payload/AppName.app` structure.
For a release-style artifact, run `make clean package FINALPACKAGE=1`.

Notes on the toolchain:

- **armv7 needs an old SDK.** 32-bit slices disappeared from the iOS 14 SDK, so
  `ARCHS = armv7 arm64` only links with an iOS 13-or-earlier SDK. On a newer
  toolchain, build with `make ARCHS=arm64 package`.
- **ldid must be available.** arm64 binaries have to carry at least a pseudo
  signature to launch on iOS 8; Theos invokes `ldid` automatically when it is
  installed, and the app silently fails to start when it is not.

## Regenerating the artwork

The generated images are committed; the large artwork masters are not. Drop
masters named `icon-master.png`, `sample-coast.png`, `sample-lake.png` and
`sample-city.png` into `tools/art/` and run:

```sh
./tools/make-assets.sh
```

That rewrites the 15 icon sizes, the 9 launch images, and the three 1600x900
gallery photos. ImageMagick (`convert`) is required.

## Installing the IPA

This is the **unsandboxed jailbreak-app** style, not a regular App Store app. For
a jailbroken iOS 8 device, install the IPA with an installer compatible with that
iOS version and a jailbreak setup that allows unsigned/ad-hoc apps (commonly via
AppSync). Theos does not sign this build with an Apple distribution certificate.

To install on a non-jailbroken device, this project needs a different, sandboxed
signing/distribution setup, including a valid Apple signing identity and
provisioning profile. Simply producing an IPA does not make it installable on
stock iOS.

## Compatibility

- Deployment target: iOS 8.0
- Requested architectures: `armv7 arm64`
- Objective-C with UIKit; no Swift, no storyboard, no Auto Layout
- Uses only APIs available on iOS 8 (`UIAlertController`, `topLayoutGuide`,
  `UIPageControl.hidesForSinglePage`, `preferredFontForTextStyle:`)
- Designed for conventional rootful jailbreak environments. Actual compatibility
  depends on the device, jailbreak, SDK, and installer.

## Known limitations

- Layout is computed in `viewDidLayoutSubviews` rather than with Auto Layout.
- Imported photos are held in memory at full resolution, which is fine for a
  handful of images but would need thumbnailing and disk caching for large
  libraries.
- No image metadata (EXIF date, location) is displayed.
