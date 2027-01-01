#import <UIKit/UIKit.h>

@interface LoginViewController : UIViewController <UIWebViewDelegate>
@property (nonatomic, copy) void (^onLoginSuccess)(NSString *cookieHeader);
@end
