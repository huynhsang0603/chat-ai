#import "LoginViewController.h"

@interface LoginViewController ()
@property (nonatomic, strong) UIWebView *webView;
@end

@implementation LoginViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Đăng nhập Google";
    
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Đóng"
                                                                             style:UIBarButtonItemStylePlain
                                                                            target:self
                                                                            action:@selector(closeTapped)];
    
    self.webView = [[UIWebView alloc] initWithFrame:self.view.bounds];
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.delegate = self;
    [self.view addSubview:self.webView];
    
    // Mở trang đăng nhập Google, sau khi xong tự chuyển hướng về Google Search
    NSURL *loginURL = [NSURL URLWithString:@"https://google.com"];
    [self.webView loadRequest:[NSURLRequest requestWithURL:loginURL]];
}

- (void)webViewDidFinishLoad:(UIWebView *)webView {
    NSString *currentURL = webView.request.URL.absoluteString;
    
    // Chỉ lưu Cookie khi đã đăng nhập xong và được chuyển về trang chủ www.google.com
    if ([currentURL containsString:@"www.google.com"]) {
        NSArray<NSHTTPCookie *> *cookies = [[NSHTTPCookieStorage sharedHTTPCookieStorage] cookiesForURL:[NSURL URLWithString:@"https://www.google.com"]];
        NSMutableArray *cookieParts = [NSMutableArray array];
        BOOL hasSession = NO;
        
        for (NSHTTPCookie *cookie in cookies) {
            [cookieParts addObject:[NSString stringWithFormat:@"%@=%@", cookie.name, cookie.value]];
            if ([cookie.name isEqualToString:@"SID"] || [cookie.name isEqualToString:@"__Secure-1PSID"]) {
                hasSession = YES;
            }
        }
        
        // Đã sửa tên biến thành hasSession cho khớp với khai báo ở trên
        if (hasSession) {
            NSString *cookieHeader = [cookieParts componentsJoinedByString:@"; "];
            [[NSUserDefaults standardUserDefaults] setObject:cookieHeader forKey:@"GoogleAICookie"];
            [[NSUserDefaults standardUserDefaults] synchronize];
            
            [self cleanupWebView];
            if (self.onLoginSuccess) {
                self.onLoginSuccess(cookieHeader);
            }
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    }
}

- (void)closeTapped {
    [self cleanupWebView];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)cleanupWebView {
    [self.webView loadHTMLString:@"" baseURL:nil];
    [self.webView stopLoading];
    self.webView.delegate = nil;
    [self.webView removeFromSuperview];
    self.webView = nil;
}

@end
