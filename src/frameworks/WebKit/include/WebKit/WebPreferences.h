#import <Foundation/Foundation.h>

@interface WebPreferences : NSObject <NSCoding>
+ (WebPreferences *)standardPreferences;
- (instancetype)initWithIdentifier:(NSString *)identifier;
@property (nonatomic, readonly, copy) NSString *identifier;
@end
