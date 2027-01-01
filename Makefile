ARCHS = armv7 arm64
TARGET = iphone:clang:10.3:10.0

# Tắt hoàn toàn Clang Modules trên cả Prefix.pch của Theos để tránh lỗi SDK 10.3
ADDITIONAL_CFLAGS = -fno-modules -Wno-deprecated-module-dot-map
ADDITIONAL_OBJCFLAGS = -fno-modules -Wno-deprecated-module-dot-map

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = GoogleAILite

GoogleAILite_FILES = main.m AppDelegate.m LoginViewController.m GoogleAIManager.m ChatViewController.m
GoogleAILite_FRAMEWORKS = UIKit Foundation MobileCoreServices

GoogleAILite_CFLAGS = -fobjc-arc -fno-modules -Wno-deprecated-module-dot-map
GoogleAILite_LDFLAGS = -Wl,-ld_classic

include $(THEOS_MAKE_PATH)/application.mk

after-install::
	install.exec "chmod +x /Applications/GoogleAILite.app/GoogleAILite && uicache -p /Applications/GoogleAILite.app"
