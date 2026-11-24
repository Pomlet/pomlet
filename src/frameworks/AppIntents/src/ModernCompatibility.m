#import <Foundation/Foundation.h>

#define ORIEL_EMPTY_CLASS(name) \
    @interface name : NSObject @end \
    @implementation name @end

ORIEL_EMPTY_CLASS(CSSearchableIndex)
ORIEL_EMPTY_CLASS(CSSearchableItem)
ORIEL_EMPTY_CLASS(CSSearchableItemAttributeSet)
ORIEL_EMPTY_CLASS(CXCall)
ORIEL_EMPTY_CLASS(CXCallObserver)
ORIEL_EMPTY_CLASS(MXCPUExceptionDiagnostic)
ORIEL_EMPTY_CLASS(MXCrashDiagnostic)
ORIEL_EMPTY_CLASS(MXDiagnostic)
ORIEL_EMPTY_CLASS(MXDiskWriteExceptionDiagnostic)
ORIEL_EMPTY_CLASS(MXHangDiagnostic)
ORIEL_EMPTY_CLASS(PHPickerViewController)
ORIEL_EMPTY_CLASS(QLThumbnailGenerationRequest)
ORIEL_EMPTY_CLASS(QLThumbnailGenerator)
ORIEL_EMPTY_CLASS(QLThumbnailRepresentation)

#undef ORIEL_EMPTY_CLASS

@interface MXMetricManager : NSObject
+ (instancetype)sharedManager;
- (void)addSubscriber:(id)subscriber;
- (void)removeSubscriber:(id)subscriber;
@end

@implementation MXMetricManager
+ (instancetype)sharedManager {
    static MXMetricManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        manager = [[self alloc] init];
    });
    return manager;
}
- (void)addSubscriber:(id)subscriber {}
- (void)removeSubscriber:(id)subscriber {}
@end
