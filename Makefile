ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Syzygy
Syzygy_FILES = Tweak.xm
Syzygy_CFLAGS = -fobjc-arc
Syzygy_FRAMEWORKS = UIKit QuartzCore
Syzygy_PRIVATE_FRAMEWORKS = MediaRemote

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += syzygyprefs
include $(THEOS_MAKE_PATH)/aggregate.mk
