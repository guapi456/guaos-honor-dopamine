#import <Foundation/Foundation.h>

@interface UIImage : NSObject
@end

@interface UIScreen : NSObject
+ (instancetype)mainScreen;
- (CGFloat)scale;
@end
