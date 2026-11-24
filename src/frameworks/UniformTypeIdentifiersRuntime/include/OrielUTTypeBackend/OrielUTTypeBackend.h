#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

NSObject * _Nullable OrielUTTypeCreateRegistered(NSString *identifier) NS_RETURNS_RETAINED __attribute__((visibility("hidden")));
NSObject * _Nullable OrielUTTypeCreateForExtension(NSString *extension, NSObject *supertype) NS_RETURNS_RETAINED __attribute__((visibility("hidden")));
NSString *OrielUTTypeIdentifier(NSObject *type) __attribute__((visibility("hidden")));
BOOL OrielUTTypeConforms(NSObject *type, NSObject *supertype) __attribute__((visibility("hidden")));
NSObject *OrielUTTypeCreateConstant(NSString *identifier) NS_RETURNS_RETAINED __attribute__((visibility("hidden")));

NS_ASSUME_NONNULL_END
