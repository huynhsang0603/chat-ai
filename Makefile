ARCHS = armv7 arm64
TARGET = iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = GoogleAILite

GoogleAILite_FILES = main.m AppDelegate.m LoginViewController.m GoogleAIManager.m ChatViewController.m
GoogleAILite_FRAMEWORKS = UIKit Foundation MobileCoreServices

GoogleAILite_CFLAGS = -fobjc-arc -fno-modules
GoogleAILite_LDFLAGS = -Wl,-ld_classic

include $(THEOS_MAKE_PATH)/application.mk

after-install::
	install.exec "chmod +x /Applications/GoogleAILite.app/GoogleAILite && uicache -p /Applications/GoogleAILite.app"
