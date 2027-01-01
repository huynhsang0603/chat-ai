# Biên dịch song song cho máy 32-bit (iOS 10) và 64-bit (iOS 10 - 14)
ARCHS = armv7 arm64

# Dùng SDK 11.2 và đặt phiên bản triển khai tối thiểu là iOS 10.0
TARGET = iphone:clang:11.2:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = GoogleAILite

# Danh sách toàn bộ các file nguồn
GoogleAILite_FILES = main.m AppDelegate.m LoginViewController.m GoogleAIManager.m ChatViewController.m

# Khai báo các Framework hệ thống
GoogleAILite_FRAMEWORKS = UIKit Foundation MobileCoreServices

# Cờ biên dịch: Bật ARC, tắt modules để tránh lỗi CoreFoundation trên SDK cũ
GoogleAILite_CFLAGS = -fobjc-arc -fno-modules

# Dùng linker cổ điển để tránh lỗi liên kết trên Xcode/macOS runner mới
GoogleAILite_LDFLAGS = -Wl,-ld_classic

include $(THEOS_MAKE_PATH)/application.mk

# Tự động cấp quyền thực thi và làm mới màn hình chính (uicache) sau khi cài .deb
after-install::
	install.exec "chmod +x /Applications/GoogleAILite.app/GoogleAILite && uicache -p /Applications/GoogleAILite.app"

