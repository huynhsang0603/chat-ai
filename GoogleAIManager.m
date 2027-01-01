#import "GoogleAIManager.h"
#import <UIKit/UIKit.h>

@interface GoogleAIManager ()
@property (nonatomic, strong) NSDictionary *config;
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

// 2. Gửi câu hỏi tới Google Search AI Mode (udm=50)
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
    
    // Nếu có gửi kèm ảnh -> Tải ảnh lên Google Lens / Search trước
    if (fileData && fileData.length > 0) {
        [self sendImageSearchQuery:prompt imageData:fileData cookie:cookie completion:completion];
        return;
    }
    
    // Gửi câu hỏi văn bản tới Google AI Mode (udm=50)
    NSString *host = self.config[@"search_host"] ?: @"www.google.com";
    NSString *path = self.config[@"search_path"] ?: @"/search";
    NSString *aiParam = self.config[@"ai_param"] ?: @"udm=50&hl=vi";
    NSString *encodedQuery = [self urlEncode:prompt];
    
    NSString *fullURLStr = [NSString stringWithFormat:@"https://%@%@?%@&q=%@", host, path, aiParam, encodedQuery];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:fullURLStr]];
    req.HTTPMethod = @"GET";
    [req setValue:cookie forHTTPHeaderField:@"Cookie"];
    [req setValue:self.config[@"user_agent"] ?: @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1" forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"vi-VN,vi;q=0.9" forHTTPHeaderField:@"Accept-Language"];
    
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
            
            // Ghi toàn bộ dữ liệu thực tế Google trả về ra /tmp để kiểm tra
            [html writeToFile:@"/tmp/google_ai_debug.html" atomically:YES encoding:NSUTF8StringEncoding error:nil];
            
            cleanReply = [self extractAIResponseFromHTML:html];
        }
        
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cleanReply.length > 0) {
                if (completion) completion(cleanReply, nil);
            } else {
                NSError *parseErr = [NSError errorWithDomain:@"GoogleAI" code:500 userInfo:@{NSLocalizedDescriptionKey: @"Google AI chưa trả về câu trả lời hoặc Cookie đã hết hạn."}];
                if (completion) completion(nil, parseErr);
            }
        });
    }] resume];
}

// 3. Gửi ảnh kèm câu hỏi qua Google Lens (https://google.com)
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
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(nil, error); });
            return;
        }
        NSString *cleanReply = nil;
        @autoreleasepool {
            NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            cleanReply = [self extractAIResponseFromHTML:html];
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

#pragma mark - Lọc văn bản sạch từ HTML Google Search AI
- (NSString *)extractAIResponseFromHTML:(NSString *)html {
    if (!html || html.length == 0) return nil;
    
    NSString *pattern = self.config[@"text_regex"] ?: @"<div[^>]*data-attrid=\"wa:/description\"[^>]*>(.*?)</div>|<div class=\"[^\"]*wDYxhc[^\"]*\"[^>]*>(.*?)</div>";
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionDotMatchesLineSeparators error:nil];
    NSArray<NSTextCheckingResult *> *matches = [regex matchesInString:html options:0 range:NSMakeRange(0, html.length)];
    
    NSMutableArray *paragraphs = [NSMutableArray array];
    for (NSTextCheckingResult *match in matches) {
        for (NSUInteger i = 1; i < match.numberOfRanges; i++) {
            NSRange r = [match rangeAtIndex:i];
            if (r.location != NSNotFound && r.length > 0) {
                NSString *rawBlock = [html substringWithRange:r];
                NSString *cleanBlock = [self stripHTMLTags:rawBlock];
                if (cleanBlock.length > 15 && ![paragraphs containsObject:cleanBlock]) {
                    [paragraphs addObject:cleanBlock];
                }
            }
        }
    }
    
    if (paragraphs.count == 0) return nil;
    return [paragraphs componentsJoinedByString:@"\n\n"];
}

- (NSString *)stripHTMLTags:(NSString *)htmlBlock {
    NSString *text = [htmlBlock stringByReplacingOccurrencesOfString:@"<br>" withString:@"\n"];
    text = [text stringByReplacingOccurrencesOfString:@"<br/>" withString:@"\n"];
    text = [text stringByReplacingOccurrencesOfString:@"</li>" withString:@"\n"];
    
    NSRegularExpression *tagRegex = [NSRegularExpression regularExpressionWithPattern:@"<[^>]+>" options:0 error:nil];
    text = [tagRegex stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@""];
    
    text = [text stringByReplacingOccurrencesOfString:@"&quot;" withString:@"\""];
    text = [text stringByReplacingOccurrencesOfString:@"&#39;" withString:@"'"];
    text = [text stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
    text = [text stringByReplacingOccurrencesOfString:@"&lt;" withString:@"<"];
    text = [text stringByReplacingOccurrencesOfString:@"&gt;" withString:@">"];
    
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)urlEncode:(NSString *)str {
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    return [str stringByAddingPercentEncodingWithAllowedCharacters:allowed];
}

@end
