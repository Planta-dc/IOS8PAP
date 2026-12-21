# TraceLock — Theos application. See README.md for the full toolchain setup.

# Which iOS SDK to build against. `latest` means "newest one in $THEOS/sdks";
# pin it when that matters, e.g. CI does `make SDK_VERSION=13.7 package` so the
# 32-bit slices come from an SDK that still has them.
SDK_VERSION ?= latest
TARGET := iphone:clang:$(SDK_VERSION):8.0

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
