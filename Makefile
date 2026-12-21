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
# libwebp is compiled into the app from the vendored sources below: iOS before 14
# has no WebP decoder of its own, and this app runs on 8.0. Only the decoder half
# of libwebp is vendored (no encoder, no mux/demux, no CLI) so the extra weight is
# the decoder and nothing else. Upstream is BSD-3-Clause; see vendor/libwebp.
WEBP_DIR = vendor/libwebp

TraceLock_FILES = main.m \
                  AppDelegate.m \
                  RootViewController.m \
                  TraceImageView.m \
                  TouchShieldView.m \
                  VolumeWatcher.m \
                  HelpViewController.m \
                  WebPImage.m \
                  $(wildcard $(WEBP_DIR)/src/dec/*.c) \
                  $(wildcard $(WEBP_DIR)/src/utils/*.c) \
                  $(wildcard $(WEBP_DIR)/src/dsp/*.c)

TraceLock_FRAMEWORKS = UIKit Foundation CoreGraphics CoreImage AVFoundation \
                       MediaPlayer QuartzCore
TraceLock_CFLAGS = -fobjc-arc -DHAVE_LIBWEBP=1 -I$(WEBP_DIR) -I$(WEBP_DIR)/src \
                   -Wno-error

# Theos turns on -Wall -Werror for everything, and C sources get only $(_CFLAGS),
# so third-party C cannot be given quieter flags on its own. -Wno-error above drops
# the blanket -Werror, and the next line puts the one diagnostic that actually
# protects iOS 8 back to fatal. It is applied after ADDITIONAL_OBJCFLAGS, so a call
# to a post-8.0 API still fails the build.
TraceLock_OBJCFLAGS = -Werror=unguarded-availability

# Mechanical iOS 8 guard. The app is compiled against a newer SDK than it runs on,
# so "it compiled" says nothing about iOS 8: a call to an API introduced in iOS 9
# or later would build fine and then crash on an iOS 8 device. With the deployment
# target at 8.0, -Wunguarded-availability makes the compiler flag exactly those
# calls unless they are wrapped in an availability check, and Theos already treats
# warnings as errors, so a hit fails the build instead of shipping the crash.
ADDITIONAL_OBJCFLAGS += -Wunguarded-availability

TraceLock_INSTALL_PATH = /Applications

# Resources/ is the default resource directory. Theos copies its contents into
# TraceLock.app, so the icons and the Default*.png launch images land at the
# bundle root, which is where iOS looks for them.
TraceLock_RESOURCE_DIRS = Resources

include $(THEOS_MAKE_PATH)/application.mk
