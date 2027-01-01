#import <Foundation/Foundation.h>

@interface GoogleAIManager : NSObject

+ (instancetype)sharedManager;

- (void)loadConfigFromGitHub:(NSString *)rawURL completion:(void (^)(BOOL success))completion;

- (void)sendMessage:(NSString *)prompt
         attachment:(NSData *)fileData
           fileName:(NSString *)fileName
         completion:(void (^)(NSString *reply, NSError *error))completion;

@end
