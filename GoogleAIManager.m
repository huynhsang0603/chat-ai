#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface GoogleAIManager : NSObject
@property (nonatomic, strong) NSDictionary *config;
@property (nonatomic, copy) NSString *atToken;
@property (nonatomic, copy) NSString *blToken;

+ (instancetype)sharedManager;
- (void)loadConfigFromGitHub:(NSString *)rawURL completion:(void (^)(BOOL success))completion;
- (void)sendMessage:(NSString *)prompt
         attachment:(NSData *)fileData
           fileName:(NSString *)fileName
           mimeType:(NSString *)mimeType
         completion:(void (^)(NSString *reply, NSError *error))completion;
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

- (void)loadConfigFromGitHub:(NSString *)rawURL completion:(void (^)(BOOL success))completion {
    NSURL *url = [NSURL URLWithString:rawURL];
    NSURLRequest *req = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10.0];
    
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (data && !error) {
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([json isKindOfClass:[NSDictionary class]]) {
                self.config = json;
                [self fetchTokensWithCompletion:completion];
                return;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(NO); });
    }] resume];
}

- (void)fetchTokensWithCompletion:(void (^)(BOOL success))completion {
    NSString *cookie = [[NSUserDefaults standardUserDefaults] stringForKey:@"GoogleAICookie"];
    if (!cookie || !self.config[@"init_url"]) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(NO); });
        return;
    }
    
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:self.config[@"init_url"]]];
    [req setValue:cookie forHTTPHeaderField:@"Cookie"];
    [req setValue:self.config[@"user_agent"] forHTTPHeaderField:@"User-Agent"];
    
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        BOOL ok = NO;
        if (data && !error) {
            @autoreleasepool {
                NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                self.atToken = [self matchRegex:self.config[@"at_regex"] inString:html];
                self.blToken = [self matchRegex:self.config[@"bl_regex"] inString:html];
                ok = (self.atToken.length > 0 && self.blToken.length > 0);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(ok); });
    }] resume];
}

// 1. Tải ảnh/tệp lên máy chủ Google để lấy đường dẫn nội bộ
- (void)uploadFileData:(NSData *)data fileName:(NSString *)fileName completion:(void (^)(NSString *uploadedPath))completion {
    NSString *cookie = [[NSUserDefaults standardUserDefaults] stringForKey:@"GoogleAICookie"];
    NSString *uploadURL = self.config[@"upload_url"] ?: @"https://googleapis.com";
    
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:uploadURL]];
    req.HTTPMethod = @"POST";
    [req setValue:cookie forHTTPHeaderField:@"Cookie"];
    [req setValue:self.config[@"user_agent"] forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"https://google.com" forHTTPHeaderField:@"Origin"];
    [req setValue:@"gemini" forHTTPHeaderField:@"Push-ID"];
    [req setValue:fileName forHTTPHeaderField:@"X-Goog-Upload-File-Name"];
    [req setValue:@"raw" forHTTPHeaderField:@"X-Goog-Upload-Protocol"];
    req.HTTPBody = data;
    
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *resData, NSURLResponse *response, NSError *error) {
        NSString *path = nil;
        if (resData && !error) {
            path = [[NSString alloc] initWithData:resData encoding:NSUTF8StringEncoding];
        }
        if (completion) completion(path);
    }] resume];
}

// 2. Gửi tin nhắn (có thể kèm hoặc không kèm tệp)
- (void)sendMessage:(NSString *)prompt
         attachment:(NSData *)fileData
           fileName:(NSString *)fileName
           mimeType:(NSString *)mimeType
         completion:(void (^)(NSString *reply, NSError *error))completion {
    
    if (fileData && fileData.length > 0) {
        [self uploadFileData:fileData fileName:fileName ?: @"upload.jpg" completion:^(NSString *uploadedPath) {
            if (!uploadedPath || uploadedPath.length == 0) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    NSError *err = [NSError errorWithDomain:@"GoogleAI" code:400 userInfo:@{NSLocalizedDescriptionKey: @"Không thể tải tệp lên Google."}];
                    if (completion) completion(nil, err);
                });
                return;
            }
            [self executeChatRequest:prompt filePath:uploadedPath fileName:fileName completion:completion];
        }];
    } else {
        [self executeChatRequest:prompt filePath:nil fileName:nil completion:completion];
    }
}

- (void)executeChatRequest:(NSString *)prompt filePath:(NSString *)filePath fileName:(NSString *)fileName completion:(void (^)(NSString *reply, NSError *error))completion {
    NSString *cookie = [[NSUserDefaults standardUserDefaults] stringForKey:@"GoogleAICookie"];
    NSString *urlStr = [NSString stringWithFormat:@"%@?bl=%@&rt=c", self.config[@"chat_url"], self.blToken];
    
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/x-www-form-urlencoded;charset=UTF-8" forHTTPHeaderField:@"Content-Type"];
    [req setValue:cookie forHTTPHeaderField:@"Cookie"];
    [req setValue:self.config[@"user_agent"] forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"https://google.com" forHTTPHeaderField:@"Origin"];
    
    NSString *escapedPrompt = [prompt stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    NSString *innerPayload = nil;
    
    if (filePath.length > 0) {
        // Payload khi có đính kèm ảnh/tệp
        innerPayload = [NSString stringWithFormat:@"[[\"%@\",0,null,[[[\"%@\",1],\"%@\"]]],null,null]", escapedPrompt, filePath, fileName];
    } else {
        // Payload chỉ có chữ
        innerPayload = [NSString stringWithFormat:@"[[\"%@\"],null,null]", escapedPrompt];
    }
    
    NSString *outerPayload = [NSString stringWithFormat:@"[null,%@]", [self jsonStringEncode:innerPayload]];
    NSString *bodyStr = [NSString stringWithFormat:@"f.req=%@&at=%@", [self urlEncode:outerPayload], [self urlEncode:self.atToken]];
    req.HTTPBody = [bodyStr dataUsingEncoding:NSUTF8StringEncoding];
    
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || !data) {
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(nil, error); });
            return;
        }
        
        NSString *cleanReply = nil;
        @autoreleasepool {
            NSString *rawText = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            NSString *extracted = [self matchRegex:self.config[@"response_regex"] inString:rawText];
            if (extracted) {
                cleanReply = [extracted stringByReplacingOccurrencesOfString:@"\\\\n" withString:@"\n"];
                cleanReply = [cleanReply stringByReplacingOccurrencesOfString:@"\\\"" withString:@"\""];
            }
        }
        
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cleanReply.length > 0) {
                if (completion) completion(cleanReply, nil);
            } else {
                NSError *parseErr = [NSError errorWithDomain:@"GoogleAI" code:500 userInfo:@{NSLocalizedDescriptionKey: @"Không lọc được câu trả lời từ Google."}];
                if (completion) completion(nil, parseErr);
            }
        });
    }] resume];
}

- (NSString *)matchRegex:(NSString *)pattern inString:(NSString *)text {
    if (!pattern || !text) return nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionDotMatchesLineSeparators error:nil];
    NSTextCheckingResult *match = [regex firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (match && match.numberOfRanges > 1) return [text substringWithRange:[match rangeAtIndex:1]];
    return nil;
}

- (NSString *)urlEncode:(NSString *)str {
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    return [str stringByAddingPercentEncodingWithAllowedCharacters:allowed];
}

- (NSString *)jsonStringEncode:(NSString *)str {
    NSData *data = [NSJSONSerialization dataWithJSONObject:@[str] options:0 error:nil];
    NSString *arrStr = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return [arrStr substringWithRange:NSMakeRange(1, arrStr.length - 2)];
}
@end
