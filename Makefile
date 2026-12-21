# iOS 8 photo viewer, built with Theos. See README.md for toolchain setup.

TARGET := iphone:clang:latest:8.0

# armv7 needs an iOS SDK that still ships 32-bit slices (Xcode <= 11 / iOS 13 SDK).
# On a toolchain that only has a newer SDK, build with: make ARCHS=arm64 package
ARCHS = armv7 arm64

PACKAGE_FORMAT = ipa
INSTALL_TARGET_PROCESSES = iOS8Starter

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = iOS8Starter
iOS8Starter_FILES = main.m AppDelegate.m RootViewController.m ZoomingScrollView.m
iOS8Starter_FRAMEWORKS = UIKit QuartzCore
iOS8Starter_CFLAGS = -fobjc-arc

iOS8Starter_INSTALL_PATH = /Applications

# Resources/ is the default resource directory. Theos copies its contents
# straight into iOS8Starter.app, which is why the icons and Default*.png launch
# images sit at the bundle root and the photos end up in iOS8Starter.app/Images/.
iOS8Starter_RESOURCE_DIRS = Resources

include $(THEOS_MAKE_PATH)/application.mk
