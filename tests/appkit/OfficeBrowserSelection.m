#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>

// Upstream MSIDConstants.h declares Default=0, AuthenticationSession=1 and
// WKWebView=2 on macOS. Probe3 is deliberately an unrecognized preferred value.
// This fixture calls only the browser-type selector, never authentication or
// shared startup. A selected type does not prove Word requested that type.
static BOOL signedIntegerType(const char *type) {
    return type && type[0] && !type[1] &&
            (type[0] == 'q' || type[0] == 'l' || type[0] == 'i');
}

int main(void) {
    struct rlimit cores = {0, 0};
    if (setrlimit(RLIMIT_CORE, &cores)) {
        puts("OFFICE BROWSER SELECTION coreLimit=0");
        return 1;
    }
    alarm(15);

    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:
                @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        BOOL loaded = bundle && [bundle loadAndReturnError:NULL];
        printf("OFFICE BROWSER SELECTION loaded=%d\n", loaded);
        if (!loaded)
            return 2;

        SEL selector = sel_registerName("availableWebViewTypeWithPreferredType:");
        const char *names[] = {
            "MSAIMSIDSystemWebViewControllerFactory",
            "MSIDSystemWebViewControllerFactory"
        };
        Class type = Nil;
        Method method = NULL;
        for (unsigned i = 0; i < sizeof(names) / sizeof(names[0]); ++i) {
            type = objc_getClass(names[i]);
            method = type ? class_getClassMethod(type, selector) : NULL;
            printf("OFFICE BROWSER SELECTION className=%s class=%d method=%d\n",
                    names[i], type != Nil, method != NULL);
            if (method)
                break;
        }
        if (!method)
            return 3;

        unsigned arguments = method_getNumberOfArguments(method);
        char *resultType = method_copyReturnType(method);
        char *selfType = arguments > 0 ? method_copyArgumentType(method, 0) : NULL;
        char *selectorType = arguments > 1 ? method_copyArgumentType(method, 1) : NULL;
        char *valueType = arguments > 2 ? method_copyArgumentType(method, 2) : NULL;
        BOOL valid = arguments == 3 && signedIntegerType(resultType) && valueType &&
                !strcmp(resultType, valueType) && selfType &&
                (!strcmp(selfType, "@") || !strcmp(selfType, "#")) && selectorType &&
                !strcmp(selectorType, ":");
        char integerType = valid ? resultType[0] : 0;
        free(resultType);
        free(selfType);
        free(selectorType);
        free(valueType);
        printf("OFFICE BROWSER SELECTION arguments=%u signatureValid=%d\n", arguments, valid);
        if (!valid)
            return 4;

        @try {
            for (int preferred = 0; preferred <= 3; ++preferred) {
                long long selected;
                switch (integerType) {
                case 'q':
                    selected = ((long long (*)(id, SEL, long long))objc_msgSend)(
                            type, selector, (long long)preferred);
                    break;
                case 'l':
                    selected = ((long (*)(id, SEL, long))objc_msgSend)(
                            type, selector, (long)preferred);
                    break;
                case 'i':
                    selected = ((int (*)(id, SEL, int))objc_msgSend)(
                            type, selector, preferred);
                    break;
                default:
                    return 4;
                }
                printf("OFFICE BROWSER SELECTION preferred=%d selected=%lld\n", preferred, selected);
            }
        } @catch (NSException *exception) {
            puts("OFFICE BROWSER SELECTION exception=1");
            return 5;
        }
        puts("OFFICE BROWSER SELECTION completed=4");
    }
    return 0;
}
