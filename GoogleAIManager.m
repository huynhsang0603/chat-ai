#import "GoogleAIManager.h"
#import <UIKit/UIKit.h>

@interface GoogleAIManager () <UIWebViewDelegate>
@property (nonatomic, strong) NSDictionary *config;
@property (nonatomic, strong) UIWebView *bgWebView;
@property (nonatomic, copy) void (^pendingCompletion)(NSString *reply, NSError *error);
@property (nonatomic, assign) BOOL hasFinishedCurrentQuery;
@end

@implementation GoogleAIManager

+ (instancetype)sharedManager {
    static GoogleAIManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[GoogleAIManager alloc] init];
    });
    return instance;
}

// 1. Tải cấu hình từ GitHub
- (void)loadConfigFromGitHub:(NSString *)rawURL completion:(void (^)(BOOL success))completion {
    NSURL *url = [NSURL URLWithString:rawURL];
    NSURLRequest *req = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10.0];
    
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        BOOL ok = NO;
        if (data && !error) {
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([json isKindOfClass:[NSDictionary class]]) {
                self.config = json;
                NSString *cookie = [[NSUserDefaults standardUserDefaults] stringForKey:@"GoogleAICookie"];
                ok = (cookie.length > 0);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(ok);
        });
    }] resume];
}

// 2. Gửi câu hỏi tới Google Search AI Mode (udm=50) bằng UIWebView chạy ngầm
- (void)sendMessage:(NSString *)prompt
         attachment:(NSData *)fileData
           fileName:(NSString *)fileName
         completion:(void (^)(NSString *reply, NSError *error))completion {
    
    NSString *cookie = [[NSUserDefaults standardUserDefaults] stringForKey:@"GoogleAICookie"];
    if (!cookie) {
        NSError *authErr = [NSError errorWithDomain:@"GoogleAI" code:401 userInfo:@{NSLocalizedDescriptionKey: @"Bạn chưa đăng nhập tài khoản Google."}];
        if (completion) completion(nil, authErr);
        return;
    }
    
    // Nếu có gửi kèm ảnh -> Tải ảnh lên Google Lens
    if (fileData && fileData.length > 0) {
        [self sendImageSearchQuery:prompt imageData:fileData cookie:cookie completion:completion];
        return;
    }
    
    // Chạy trên Main Thread để điều khiển UIWebView ngầm
    dispatch_async(dispatch_get_main_queue(), ^{
        [self cleanupBackgroundWebView];
        
        self.pendingCompletion = completion;
        self.hasFinishedCurrentQuery = NO;
        
        NSString *host = self.config[@"search_host"] ?: @"www.google.com";
        NSString *path = self.config[@"search_path"] ?: @"/search";
        NSString *aiParam = self.config[@"ai_param"] ?: @"udm=50&hl=vi";
        NSString *encodedQuery = [self urlEncode:prompt];
        NSString *fullURLStr = [NSString stringWithFormat:@"https://%@%@?%@&q=%@", host, path, aiParam, encodedQuery];
        
        // Tạo UIWebView kích thước nhỏ chạy ngầm (tự dùng chung Cookie trong NSHTTPCookieStorage)
        self.bgWebView = [[UIWebView alloc] initWithFrame:CGRectMake(0, 0, 375, 667)];
        self.bgWebView.delegate = self;
        
        NSURL *url = [NSURL URLWithString:fullURLStr];
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
        [req setValue:cookie forHTTPHeaderField:@"Cookie"];
        [self.bgWebView loadRequest:req];
        
        // Hẹn giờ dự phòng tối đa 12 giây nếu trang tải quá chậm
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!self.hasFinishedCurrentQuery) {
                [self extractTextFromBackgroundWebView];
            }
        });
    });
}

#pragma mark - UIWebViewDelegate (Đợi JS render xong câu trả lời AI)

- (void)webViewDidFinishLoad:(UIWebView *)webView {
    if (webView != self.bgWebView || self.hasFinishedCurrentQuery) return;
    
    // Đợi thêm 3.5 giây sau khi tải xong khung trang để JavaScript của Google AI gõ xong chữ
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.hasFinishedCurrentQuery) {
            [self extractTextFromBackgroundWebView];
        }
    });
}

- (void)webView:(UIWebView *)webView didFailLoadWithError:(NSError *)error {
    if (webView != self.bgWebView || self.hasFinishedCurrentQuery) return;
    if (error.code == NSURLErrorCancelled) return;
    
    self.hasFinishedCurrentQuery = YES;
    void (^comp)(NSString *, NSError *) = self.pendingCompletion;
    [self cleanupBackgroundWebView];
    if (comp) comp(nil, error);
}

// Rút văn bản sạch bằng JavaScript trực tiếp từ DOM đã render
- (void)extractTextFromBackgroundWebView {
    if (self.hasFinishedCurrentQuery || !self.bgWebView) return;
    self.hasFinishedCurrentQuery = YES;
    
    // Lấy toàn bộ chữ hiển thị trên trang (đã loại bỏ thẻ HTML/script)
    NSString *jsScript = @"document.body.innerText";
    NSString *rawPageText = [self.bgWebView stringByEvaluatingJavaScriptFromString:jsScript];
    
    // Ghi log văn bản thực tế ra /tmp để kiểm tra nếu cần
    [rawPageText writeToFile:@"/tmp/google_ai_debug.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
    
    NSString *cleanReply = [self cleanGoogleSearchText:rawPageText];
    
    void (^comp)(NSString *, NSError *) = self.pendingCompletion;
    [self cleanupBackgroundWebView];
    
    if (cleanReply.length > 0) {
        if (comp) comp(cleanReply, nil);
    } else {
        NSError *err = [NSError errorWithDomain:@"GoogleAI" code:500 userInfo:@{NSLocalizedDescriptionKey: @"Không lấy được nội dung từ Google AI. Hãy kiểm tra lại mạng hoặc đăng nhập lại."}];
        if (comp) comp(nil, err);
    }
}

// Lọc bỏ các dòng menu thừa của thanh tìm kiếm Google để giữ lại phần trả lời chính
- (NSString *)cleanGoogleSearchText:(NSString *)rawText {
    if (!rawText || rawText.length == 0) return nil;
    
    NSArray<NSString *> *lines = [rawText componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSMutableArray<NSString *> *validLines = [NSMutableArray array];
    
    NSArray *ignoreList = @[@"Chế độ AI", @"Tất cả", @"Hình ảnh", @"Video", @"Tin tức", @"Mua sắm", @"Thêm", @"Công cụ", @"Tìm kiếm", @"Đăng nhập", @"Cài đặt", @"Quyền riêng tư", @"Điều khoản"];
    
    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        // Chỉ giữ các đoạn văn có độ dài ý nghĩa (> 25 ký tự) và không nằm trong menu điều hướng
        if (trimmed.length > 25 && ![ignoreList containsObject:trimmed]) {
            if (![validLines containsObject:trimmed]) {
                [validLines addObject:trimmed];
            }
        }
        // Giới hạn lấy tối đa 8 đoạn văn đầu tiên (phần trả lời chính của AI)
        if (validLines.count >= 8) break;
    }
    
    return [validLines componentsJoinedByString:@"\n\n"];
}

// Giải phóng triệt để RAM của UIWebView ngầm ngay sau khi lấy xong chữ
- (void)cleanupBackgroundWebView {
    if (self.bgWebView) {
        [self.bgWebView loadHTMLString:@"" baseURL:nil];
        [self.bgWebView stopLoading];
        self.bgWebView.delegate = nil;
        self.bgWebView = nil;
    }
    self.pendingCompletion = nil;
}

#pragma mark - Gửi ảnh kèm câu hỏi qua Google Lens

- (void)sendImageSearchQuery:(NSString *)prompt imageData:(NSData *)imageData cookie:(NSString *)cookie completion:(void (^)(NSString *reply, NSError *error))completion {
    NSString *boundary = @"----GoogleAILiteBoundary7MA4YWxkTrZu0gW";
    NSString *lensHost = self.config[@"lens_host"] ?: @"https://google.com";
    NSString *lensPath = self.config[@"lens_path"] ?: @"/v3/upload";
    NSString *urlStr = [NSString stringWithFormat:@"https://%@%@?hl=vi&q=%@", lensHost, lensPath, [self urlEncode:prompt]];
    
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    req.HTTPMethod = @"POST";
    [req setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
    [req setValue:cookie forHTTPHeaderField:@"Cookie"];
    [req setValue:self.config[@"user_agent"] ?: @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15" forHTTPHeaderField:@"User-Agent"];
    
    NSMutableData *body = [NSMutableData data];
    [body appendData:[[NSString stringWithFormat:@"--%@\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:[@"Content-Disposition: form-data; name=\"encoded_image\"; filename=\"image.jpg\"\r\n" dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:[@"Content-Type: image/jpeg\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:imageData];
    [body appendData:[[NSString stringWithFormat:@"\r\n--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
    req.HTTPBody = body;
        [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || !data) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, error);
            });
            return;
        }
        
        NSString *cleanReply = nil;
        @autoreleasepool {
            NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            // Ghi file log phân tích ảnh ra /tmp để kiểm tra nếu cần
            [html writeToFile:@"/tmp/google_lens_debug.html" atomically:YES encoding:NSUTF8StringEncoding error:nil];
            
            NSRegularExpression *tagRegex = [NSRegularExpression regularExpressionWithPattern:@"<[^>]+>" options:0 error:nil];
            NSString *plain = [tagRegex stringByReplacingMatchesInString:html options:0 range:NSMakeRange(0, html.length) withTemplate:@"\n"];
            cleanReply = [self cleanGoogleSearchText:plain];
        }
        
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cleanReply.length > 0) {
                if (completion) completion(cleanReply, nil);
            } else {
                NSError *err = [NSError errorWithDomain:@"GoogleAI" code:500 userInfo:@{NSLocalizedDescriptionKey: @"Không đọc được phân tích hình ảnh từ Google."}];
                if (completion) completion(nil, err);
            }
        });
    }] resume];
}

- (NSString *)urlEncode:(NSString *)str {
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    return [str stringByAddingPercentEncodingWithAllowedCharacters:allowed];
}

@end
