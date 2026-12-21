# IOS8PAP

An iOS 8 Theos Objective-C starter project (programmatic UIKit, no storyboards).
Targets iOS 8.0 on `armv7` + `arm64`, packaged as an IPA for jailbroken devices.

## Project layout

```
Makefile              Theos application build (IPA packaging, armv7 + arm64)
control               Debian control file (package name/version metadata)
main.m                UIApplicationMain entry point
AppDelegate.h/.m      Window + root view controller setup
RootViewController.h/.m  Programmatic UI: title, tap counter, button
Resources/Info.plist  App bundle Info.plist (bundle id, version, device family)
```

## Build an IPA on Linux

1. Set up Theos, its Linux cross-compilation toolchain, and iOS SDK. Confirm the toolchain can build both `armv7` and `arm64`.
2. Change `CFBundleIdentifier` in `Resources/Info.plist` to a unique identifier. Keep the `Package` field in `control` consistent if you want the package filename to match.
3. From the project directory, run:

   ```sh
   make clean package
   ```

The Makefile selects `PACKAGE_FORMAT = ipa`; Theos uses the root `control` file for IPA name/version metadata. The output is under `packages/` and has the usual `Payload/AppName.app` structure. For a release-style artifact, run `make clean package FINALPACKAGE=1`.

## Installing the IPA

This is the **unsandboxed jailbreak-app** style, not a regular App Store app. For a jailbroken iOS 8 device, install the IPA with an installer compatible with that iOS version and a jailbreak setup that allows unsigned/ad-hoc apps (commonly via AppSync). Theos does not sign this build with an Apple distribution certificate.

To install on a non-jailbroken device, this project needs a different, sandboxed signing/distribution setup, including a valid Apple signing identity and provisioning profile. Simply producing an IPA does not make it installable on stock iOS.

## Compatibility

- Deployment target: iOS 8.0
- Requested architectures: `armv7 arm64`
- Objective-C with UIKit; no Swift or storyboard
- Designed for conventional rootful jailbreak environments. Actual compatibility depends on the device, jailbreak, SDK, and installer.
