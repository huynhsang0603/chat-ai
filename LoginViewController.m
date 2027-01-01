#import <UIKit/UIKit.h>

@interface LoginViewController : UIViewController <UIWebViewDelegate>
@property (nonatomic, strong) UIWebView *webView;
@property (nonatomic, copy) void (^onLoginSuccess)(NSString *cookieHeader);
@end

@implementation LoginViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Đăng nhập Google";
    
    self.webView = [[UIWebView alloc] initWithFrame:self.view.bounds];
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.delegate = self;
    [self.view addSubview:self.webView];
    
   // Sửa URL mở trang đăng nhập trong viewDidLoad:
NSURL *loginURL = [NSURL URLWithString:@"https://google.com"];
[self.webView loadRequest:[NSURLRequest requestWithURL:loginURL]];

}

- (void)webViewDidFinishLoad:(UIWebView *)webView {
    NSString *currentURL = webView.request.URL.absoluteString;
    // Khi đã chuyển hướng thành công vào trang AI
   if ([currentURL containsString:@"www.google.com"]) {
    NSArray<NSHTTPCookie *> *cookies = [[NSHTTPCookieStorage sharedHTTPCookieStorage] cookiesForURL:[NSURL URLWithString:@"https://google.com"]];
    NSMutableArray *cookieParts = [NSMutableArray array];
    BOOL hasSession = NO;
    
    for (NSHTTPCookie *cookie in cookies) {
        [cookieParts addObject:[NSString stringWithFormat:@"%@=%@", cookie.name, cookie.value]];
        if ([cookie.name isEqualToString:@"SID"] || [cookie.name isEqualToString:@"__Secure-1PSID"]) {
            hasSession = YES;
        }
    }
        
        if (hasSecureCookie) {
            NSString *cookieHeader = [cookieParts componentsJoinedByString:@"; "];
            [[NSUserDefaults standardUserDefaults] setObject:cookieHeader forKey:@"GoogleAICookie"];
            [[NSUserDefaults standardUserDefaults] synchronize];
            
            // Giải phóng triệt để RAM của UIWebView
            [self.webView loadHTMLString:@"" baseURL:nil];
            [self.webView stopLoading];
            self.webView.delegate = nil;
            [self.webView removeFromSuperview];
            self.webView = nil;
            
            if (self.onLoginSuccess) {
                self.onLoginSuccess(cookieHeader);
            }
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    }
}
@end
