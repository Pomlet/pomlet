#import <CoreFoundation/CoreFoundation.h>
#import <CoreText/CoreText.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    assert(CFEqual(kCTKernAttributeName, CFSTR("NSKern")));
    puts("PASS native CoreText NSKern attribute name");
    return 0;
}
