#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>
#if (defined(TEST_WEBKIT) + defined(TEST_UTI) + defined(TEST_NOTIFICATION) + defined(TEST_CONTACTS) + defined(TEST_COREIMAGE) + defined(TEST_COREVIDEO)) != 1
#error Select exactly one framework subset to exercise.
#endif

#if defined(TEST_WEBKIT)
#import <WebKit/WebKit.h>
#import <dispatch/dispatch.h>
#elif defined(TEST_UTI)
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#elif defined(TEST_NOTIFICATION)
#import <UserNotifications/UserNotifications.h>
#elif defined(TEST_CONTACTS)
#import <Contacts/Contacts.h>
#elif defined(TEST_COREIMAGE)
#import <CoreImage/CoreImage.h>
#elif defined(TEST_COREVIDEO)
#import <CoreVideo/CoreVideo.h>
#include <unistd.h>
#endif
#if defined(TEST_COREVIDEO)
static int destroyedCaptures;
@interface DisplayLinkCapture : NSObject @end
@implementation DisplayLinkCapture
- (void)dealloc { ++destroyedCaptures; [super dealloc]; }
@end
#endif

int main(void)
{
    @autoreleasepool {
#if defined(TEST_WEBKIT)
        WKContentWorld **pages = calloc(32, sizeof(*pages));
        WKContentWorld **defaults = calloc(32, sizeof(*defaults));
        dispatch_apply(32, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t i) {
            @autoreleasepool {
                pages[i] = WKContentWorld.pageWorld;
                defaults[i] = WKContentWorld.defaultClientWorld;
            }
        });
        for (size_t i = 0; i < 32; ++i) {
            assert(pages[i] == pages[0] && defaults[i] == defaults[0]);
        }
        assert(pages[0] != defaults[0]);
        assert(pages[0].name == nil && defaults[0].name == nil);
        NSMutableString *name = [NSMutableString stringWithString:@"pomlet.world"];
        WKContentWorld *named = [[WKContentWorld worldWithName:name] retain];
        [name appendString:@".changed"];
        assert([named.name isEqualToString:@"pomlet.world"]);
        assert(named == [WKContentWorld worldWithName:@"pomlet.world"]);
        assert(named != [WKContentWorld worldWithName:@"pomlet.other"]);
        assert(named != [WKContentWorld worldWithName:@"pageWorld"]);
        assert([WKContentWorld worldWithName:@"pageWorld"] != pages[0]);
        dispatch_apply(32, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t i) {
            @autoreleasepool {
                assert([WKContentWorld worldWithName:@"pomlet.world"] == named);
            }
        });
        [named release];
        NSMapTable *weak = [NSMapTable strongToWeakObjectsMapTable];
        @autoreleasepool {
            WKContentWorld *temporary = [WKContentWorld worldWithName:@"pomlet.temporary"];
            [weak setObject:temporary forKey:@"temporary"];
            assert([weak objectForKey:@"temporary"] == temporary);
        }
        assert([weak objectForKey:@"temporary"] == nil);
        WKWebpagePreferences *prefs = [[WKWebpagePreferences alloc] init];
        assert(prefs.allowsContentJavaScript && !prefs.lockdownModeEnabled);
        prefs.allowsContentJavaScript = NO;
        prefs.lockdownModeEnabled = YES;
        assert(!prefs.allowsContentJavaScript && prefs.lockdownModeEnabled);
        [prefs release];
        assert([WebUndefined undefined] == [WebUndefined undefined]);
        assert(WebArchivePboardType && WKWebsiteDataTypeCookies);
        free(pages);
        free(defaults);
        puts("PASS WebKit world identity, names, concurrent access, released world lifetime and preferences; browser execution unsupported");
#elif defined(TEST_UTI)
        UTType *parent = [UTType exportedTypeWithIdentifier:@"org.pomlet.parent"];
        UTType *child = [UTType importedTypeWithIdentifier:@"org.pomlet.child" conformingToType:parent];
        UTType *leaf = [UTType exportedTypeWithIdentifier:@"org.pomlet.leaf" conformingToType:child];
        UTType *equal = [UTType exportedTypeWithIdentifier:@"ORG.POMLET.CHILD"];
        assert([child conformsToType:parent] && [leaf conformsToType:parent]);
        assert([child conformsToType:equal]);
        assert([child isSubtypeOfType:parent] && [parent isSupertypeOfType:child]);
        assert([leaf isSubtypeOfType:parent] && [parent isSupertypeOfType:leaf]);
        assert(![child isSubtypeOfType:child] && ![child isSupertypeOfType:child]);
        assert(![child isSubtypeOfType:equal] && ![child isSupertypeOfType:equal]);
        assert(![parent isSubtypeOfType:child] && ![child isSupertypeOfType:parent]);
        assert(![child isSubtypeOfType:nil] && ![child isSupertypeOfType:nil]);
        puts("PASS UTType strict subtype/supertype, equality and transitive supplied parents; system type database unsupported");
#elif defined(TEST_NOTIFICATION)
        UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
        assert(center && center == UNUserNotificationCenter.currentNotificationCenter);
        NSObject *delegate = [[NSObject alloc] init];
        center.delegate = (id)delegate;
        @autoreleasepool { assert(center.delegate == (id)delegate); }
        [delegate release];
        assert(center.delegate == nil);
        NSObject *first = [[NSObject alloc] init], *second = [[NSObject alloc] init];
        center.delegate = (id)first;
        center.delegate = (id)second;
        [first release];
        @autoreleasepool { assert(center.delegate == (id)second); }
        center.delegate = nil;
        assert(center.delegate == nil);
        [second release];
        puts("PASS notification center singleton and zeroing weak delegate lifetime/replacement; scheduling unsupported");
#elif defined(TEST_CONTACTS)
        assert([CNContactIdentifierKey isEqualToString:@"identifier"]);
        puts("PASS Contacts identifier key export; contact store not exercised");
#elif defined(TEST_COREIMAGE)
        CIFilter *filter = [CIFilter filterWithName:@"CIColorControls"];
        assert(filter && [filter.name isEqualToString:@"CIColorControls"]);
        NSObject *image = [[[NSObject alloc] init] autorelease];
        [filter setValue:image forKey:kCIInputImageKey];
        [filter setValue:@0.25 forKey:kCIInputSaturationKey];
        assert([[filter valueForKey:kCIInputSaturationKey] isEqual:@0.25]);
        assert((id)filter.outputImage == image);
        assert([filter.inputKeys containsObject:kCIInputImageKey]);
        [filter setValue:nil forKey:kCIInputSaturationKey];
        assert(![filter.inputKeys containsObject:kCIInputSaturationKey]);
        [filter setDefaults];
        assert(filter.outputImage == nil && filter.inputKeys.count == 0);
        assert(kCIApplyOptionExtent && kCIAttributeDefault && kCISamplerFilterNearest && kCIContextAllowLowPower);
        puts("PASS CoreImage KVC passthrough storage/removal/default reset and constants; filtering unsupported");
#elif defined(TEST_COREVIDEO)
        CVDisplayLinkRef link = NULL;
        assert(CVDisplayLinkCreateWithCGDisplay(1, &link) == kCVReturnSuccess && link);
        assert(CVDisplayLinkRetain(link) == link);
        CVDisplayLinkRelease(link);
        CVTimeStamp first = {0}, second = {0};
        assert(CVDisplayLinkGetCurrentTime(NULL, &first) == kCVReturnInvalidArgument);
        assert(CVDisplayLinkGetCurrentTime(link, NULL) == kCVReturnInvalidArgument);
        CVTimeStamp invalidVersion;
        memset(&invalidVersion, 0x5A, sizeof(invalidVersion));
        invalidVersion.version = 1;
        CVTimeStamp originalInvalid = invalidVersion;
        assert(CVDisplayLinkGetCurrentTime(link, &invalidVersion) == kCVReturnInvalidArgument);
        assert(memcmp(&invalidVersion, &originalInvalid, sizeof(invalidVersion)) == 0);
        assert(CVDisplayLinkGetCurrentTime(link, &first) == kCVReturnSuccess);
        usleep(10000);
        assert(CVDisplayLinkGetCurrentTime(link, &second) == kCVReturnSuccess);
        assert(second.hostTime > first.hostTime && second.videoTime > first.videoTime);
        assert(CVGetHostClockFrequency() == 1000000000.0);
        assert(first.videoTimeScale == 1000000000);
        assert(first.flags & kCVTimeStampHostTimeValid);
        CVTimeStamp translated;
        memset(&translated, 0x5A, sizeof(translated));
        translated.version = 0;
        translated.flags = kCVTimeStampVideoTimeValid;
        CVTimeStamp originalTranslated = translated;
        assert(CVDisplayLinkTranslateTime(link, &first, &translated) == kCVReturnError);
        assert(memcmp(&translated, &originalTranslated, sizeof(translated)) == 0);
        assert(CVDisplayLinkTranslateTime(NULL, &first, &translated) == kCVReturnInvalidArgument);
        assert(CVDisplayLinkTranslateTime(link, NULL, &translated) == kCVReturnInvalidArgument);
        assert(CVDisplayLinkTranslateTime(link, &first, NULL) == kCVReturnInvalidArgument);
        assert(CVDisplayLinkTranslateTime(link, &invalidVersion, &translated) == kCVReturnInvalidArgument);
        assert(CVDisplayLinkTranslateTime(link, &first, &invalidVersion) == kCVReturnInvalidArgument);
        __block int called = 0;
        DisplayLinkCapture *capture = [[DisplayLinkCapture alloc] init];
        @autoreleasepool {
            assert(CVDisplayLinkSetOutputHandler(link, ^CVReturn(CVDisplayLinkRef sender, const CVTimeStamp *now, const CVTimeStamp *output, CVOptionFlags input, CVOptionFlags *flags) {
                (void)capture; ++called; return kCVReturnSuccess;
            }) == kCVReturnSuccess);
            [capture release];
        }
        assert(destroyedCaptures == 0);
        DisplayLinkCapture *replacement = [[DisplayLinkCapture alloc] init];
        @autoreleasepool {
            assert(CVDisplayLinkSetOutputHandler(link, ^CVReturn(CVDisplayLinkRef sender, const CVTimeStamp *now, const CVTimeStamp *output, CVOptionFlags input, CVOptionFlags *flags) {
                (void)replacement; ++called; return kCVReturnSuccess;
            }) == kCVReturnSuccess);
            [replacement release];
        }
        assert(destroyedCaptures == 1);
        CVDisplayLinkRelease(link);
        assert(destroyedCaptures == 2 && called == 0);
        puts("PASS CoreVideo synthetic monotonic timestamp, parameter and retained handler lifecycle; scheduling unsupported");
#endif
    }
    return 0;
}
