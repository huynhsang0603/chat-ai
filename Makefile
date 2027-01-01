ARCHS = armv7 arm64
TARGET = iphone:clang:10.3:10.0

ADDITIONAL_CFLAGS = -fno-modules -Wno-deprecated-module-dot-map
ADDITIONAL_OBJCFLAGS = -fno-modules -Wno-deprecated-module-dot-map

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = GoogleAILite

GoogleAILite_FILES = main.m AppDelegate.m LoginViewController.m GoogleAIManager.m ChatViewController.m

# Bổ sung CoreGraphics để có sẵn _CGRectZero trên kiến trúc 32-bit armv7
GoogleAILite_FRAMEWORKS = UIKit Foundation CoreGraphics MobileCoreServices

GoogleAILite_CFLAGS = -fobjc-arc -fno-modules -Wno-deprecated-module-dot-map

# Bổ sung -Wl,-U,_objc_msgSend_stret để vượt qua lỗi thiếu symbol 32-bit trên Xcode mới
GoogleAILite_LDFLAGS = -Wl,-ld_classic -Wl,-U,_objc_msgSend_stret

include $(THEOS_MAKE_PATH)/application.mk

after-install::
	install.exec "chmod +x /Applications/GoogleAILite.app/GoogleAILite && uicache -p /Applications/GoogleAILite.app"
