#import <Foundation/Foundation.h>

#define POMLET_EMPTY_CLASS(name) \
    @interface name : NSObject @end \
    @implementation name @end

POMLET_EMPTY_CLASS(PHPickerViewController)

#undef POMLET_EMPTY_CLASS
