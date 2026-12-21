ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = SyzygyPrefs
SyzygyPrefs_FILES = SyzygyPrefs.mm
SyzygyPrefs_INSTALL_PATH = /Library/PreferenceBundles
SyzygyPrefs_PRIVATE_FRAMEWORKS = Preferences
SyzygyPrefs_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/com.astro.syzygy.plist$(ECHO_END)
