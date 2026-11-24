#import <Foundation/Foundation.h>

#define ORIEL_EMPTY_CLASS(name) \
    @interface name : NSObject @end \
    @implementation name @end

ORIEL_EMPTY_CLASS(PHPickerViewController)

#undef ORIEL_EMPTY_CLASS
