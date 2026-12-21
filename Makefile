# TraceLock — Theos application. See README.md for the full toolchain setup.

# Compile SDK. `latest` means "newest one in $THEOS/sdks". Pin it when that
# matters: CI uses an older SDK (e.g. 9.3) because 32-bit slices are gone from
# the iOS 14+ SDKs.
SDK_VERSION ?= latest

# Deployment target: the iOS version the app RUNS on. This is what makes the
# app an iOS 8 app; the SDK above only affects which headers get compiled
# against. CI asserts that the build really used 8.0.
DEPLOYMENT_TARGET ?= 8.0

TARGET := iphone:clang:$(SDK_VERSION):$(DEPLOYMENT_TARGET)

# armv7s (iPhone 5) and armv7 are 32-bit slices. Apple stopped shipping 32-bit
# slices in the iOS 14 SDK, so this line needs an iOS <= 13 SDK. On a newer
# toolchain, build 64-bit only:  make ARCHS=arm64 package
ARCHS = armv7 armv7s arm64

INSTALL_TARGET_PROCESSES = TraceLock

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = TraceLock
TraceLock_FILES = main.m \
                  AppDelegate.m \
                  RootViewController.m \
                  TraceImageView.m \
                  TouchShieldView.m \
                  VolumeWatcher.m \
                  HelpViewController.m

TraceLock_FRAMEWORKS = UIKit Foundation CoreGraphics CoreImage AVFoundation \
                       MediaPlayer QuartzCore
TraceLock_CFLAGS = -fobjc-arc

TraceLock_INSTALL_PATH = /Applications

# Resources/ is the default resource directory. Theos copies its contents into
# TraceLock.app, so the icons and Default*.png launch images land at the bundle
# root and the built-in demo photo ends up in TraceLock.app/Images/.
TraceLock_RESOURCE_DIRS = Resources

include $(THEOS_MAKE_PATH)/application.mk
