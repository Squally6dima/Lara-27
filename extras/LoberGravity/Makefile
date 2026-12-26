ARCHS = arm64 arm64e
TARGET := iphone:clang:latest:15.0
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = LoberGravity
LoberGravity_FILES = Tweak.xm GravityManager.m
LoberGravity_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
LoberGravity_FRAMEWORKS = UIKit CoreMotion QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk
