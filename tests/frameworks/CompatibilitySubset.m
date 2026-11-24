#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

#if (defined(TEST_AVFAUDIO) + defined(TEST_AVFOUNDATION) + defined(TEST_ADDRESSBOOK) + defined(TEST_AUTHENTICATION) + defined(TEST_TOKEN)) != 1
#error Select exactly one framework subset to exercise.
#endif
#if defined(TEST_AVFAUDIO)
#import <AVFAudio/AVFAudio.h>
#elif defined(TEST_AVFOUNDATION)
#import <AVFoundation/AVFoundation.h>
#elif defined(TEST_ADDRESSBOOK)
#import <AddressBook/AddressBook.h>
#import <AddressBook/ABAddressBookC.h>
#import <AddressBook/ABGlobalsC.h>
#elif defined(TEST_AUTHENTICATION)
#import <AuthenticationServices/AuthenticationServices.h>
#elif defined(TEST_TOKEN)
#import <CryptoTokenKit/CryptoTokenKit.h>
#endif

#if defined(TEST_TOKEN)
static int destroyed;
@interface Capture : NSObject @end
@implementation Capture
- (void)dealloc { ++destroyed; [super dealloc]; }
@end
#endif

int main(void)
{
    @autoreleasepool {
#if defined(TEST_AVFAUDIO)
        assert(AVSpeechUtteranceDefaultSpeechRate == 0.5f);
        assert([AVSpeechSynthesisVoice class] && [AVSpeechUtterance class]);
        AVSpeechSynthesizer *synth = [[AVSpeechSynthesizer alloc] init];
        assert(synth != nil);
        [synth release];
        puts("PASS AVFAudio default speech rate and empty class lifecycle; synthesis unsupported");
#elif defined(TEST_AVFOUNDATION)
        assert([AVAssetExportPresetPassthrough isEqualToString:@"AVAssetExportPresetPassthrough"]);
        assert([AVFileTypeAIFF isEqualToString:@"public.aiff-audio"]);
        assert([AVFileTypeWAVE isEqualToString:@"com.microsoft.waveform-audio"]);
        puts("PASS AVFoundation public export/file constants; media export not exercised");
#elif defined(TEST_ADDRESSBOOK)
        ABAddressBookRef book = ABGetSharedAddressBook();
        assert(book && book == ABGetSharedAddressBook());
        CFArrayRef people = ABCopyArrayOfAllPeople(book);
        CFArrayRef groups = ABCopyArrayOfAllGroups(book);
        assert(people && groups && CFArrayGetCount(people) == 0 && CFArrayGetCount(groups) == 0);
        CFRelease(people); CFRelease(groups);
        assert(ABGetMe(book) == NULL);
        assert(ABCopyRecordForUniqueId(book, CFSTR("unknown")) == NULL);
        assert(ABMultiValueCount(NULL) == 0);
        assert(ABMultiValueCopyValueAtIndex(NULL, -1) == NULL);
        assert(ABMultiValueCopyValueAtIndex(NULL, 0) == NULL);
        assert(ABMultiValueCopyLabelAtIndex(NULL, 0) == NULL);
        assert(ABMultiValueCopyPrimaryIdentifier(NULL) == NULL);
        assert(ABMultiValueIndexForIdentifier(NULL, CFSTR("unknown")) == kCFNotFound);
        assert(ABRecordCopyValue(NULL, CFSTR("unknown")) == NULL);
        assert(kABGroupNameProperty && kABNoteProperty && kABAddressStreetKey);
        assert(kABPhoneMobileLabel && kABRelatedNamesProperty);
        puts("PASS AddressBook empty inventory, nil lookups and CF copy ownership; real records/multivalues unsupported");
#elif defined(TEST_AUTHENTICATION)
        assert([ASAuthorizationErrorDomain isEqualToString:@"com.apple.AuthenticationServices.AuthorizationError"]);
        assert([ASAuthorizationOperationLogin isEqualToString:@"login"]);
        assert([ASAuthorizationOperationRefresh isEqualToString:@"refresh"]);
        puts("PASS AuthenticationServices public constants; authentication unsupported");
#elif defined(TEST_TOKEN)
        __block int inserted = 0;
        Capture *capture = [[Capture alloc] init];
        TKTokenWatcher *watcher = [[TKTokenWatcher alloc] initWithInsertionHandler:^(NSString *tokenID) {
            (void)capture; (void)tokenID; ++inserted;
        }];
        [capture release];
        assert(destroyed == 0 && inserted == 0);
        assert(watcher.tokenIDs && watcher.tokenIDs.count == 0);
        assert([watcher tokenInfoForTokenID:@"unknown"] == nil);
        __block int removed = 0;
        [watcher addRemovalHandler:^(NSString *tokenID) {
            assert([tokenID isEqualToString:@"unknown"]); ++removed;
        } forTokenID:@"unknown"];
        assert(removed == 1 && inserted == 0);
        [watcher addRemovalHandler:nil forTokenID:@"unknown"];
        [watcher setInsertionHandler:nil];
        assert(destroyed == 1);
        Capture *second = [[Capture alloc] init];
        [watcher setInsertionHandler:^(NSString *tokenID) { (void)second; (void)tokenID; }];
        [second release];
        assert(destroyed == 1);
        [watcher release];
        assert(destroyed == 2);
        watcher = [[TKTokenWatcher alloc] init];
        assert(watcher.tokenIDs.count == 0);
        [watcher release];
        puts("PASS TKTokenWatcher empty inventory, absent token removal, copied handler replacement/deallocation; hardware unsupported");
#endif
    }
    return 0;
}
