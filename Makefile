TARGET := iphone:clang:latest:8.0
ARCHS = armv7 arm64
PACKAGE_FORMAT = ipa
INSTALL_TARGET_PROCESSES = iOS8Starter

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = iOS8Starter
iOS8Starter_FILES = main.m AppDelegate.m RootViewController.m
iOS8Starter_FRAMEWORKS = UIKit CoreGraphics QuartzCore
iOS8Starter_CFLAGS = -fobjc-arc

iOS8Starter_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
