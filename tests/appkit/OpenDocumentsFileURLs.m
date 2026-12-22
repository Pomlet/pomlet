// An application reads the files of an "open documents" Apple Event with -[NSAppleEventDescriptor fileURLValue].
// The event is sent to this process, so its handler runs as in an application that is already running when
// another file is opened in it. Items arrive as bookmark data or as file URLs; both must yield the file's URL.
#import <CoreServices/CoreServices.h>
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void check(BOOL ok, const char *name) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface OpenDocumentsHandler : NSObject
@property (nonatomic, retain) NSArray<NSURL *> *received;
@end

@implementation OpenDocumentsHandler
- (void)openDocuments:(NSAppleEventDescriptor *)event withReply:(NSAppleEventDescriptor *)reply {
    (void) reply;
    NSAppleEventDescriptor *list = [event paramDescriptorForKeyword:keyDirectObject];
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];

    for (NSInteger index = 1; index <= [list numberOfItems]; index++) {
        NSURL *url = [[list descriptorAtIndex:index] fileURLValue];
        [urls addObject:url ?: (id) [NSNull null]];
    }

    self.received = urls;
}
@end

static BOOL sameFile(id candidate, NSURL *expected) {
    return [candidate isKindOfClass:[NSURL class]] && [candidate isFileURL]
        && [[[candidate URLByResolvingSymlinksInPath] path] isEqualToString:[[expected URLByResolvingSymlinksInPath] path]];
}

int main(void) {
    @autoreleasepool {
        NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:@"OpenDocumentsFileURLs"];
        [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL];
        NSURL *bookmarked = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:@"bookmarked deck.pptx"]];
        NSURL *plain = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:@"plain.txt"]];
        [[NSData data] writeToURL:bookmarked atomically:YES];
        [[NSData data] writeToURL:plain atomically:YES];

        NSData *bookmark = [bookmarked bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:NULL];
        check(bookmark != nil, "bookmark data for an existing file");

        NSAppleEventDescriptor *bookmarkItem = [NSAppleEventDescriptor descriptorWithDescriptorType:typeBookmarkData data:bookmark];
        NSData *urlBytes = [[plain absoluteString] dataUsingEncoding:NSUTF8StringEncoding];
        NSAppleEventDescriptor *urlItem = [NSAppleEventDescriptor descriptorWithDescriptorType:typeFileURL data:urlBytes];
        check(sameFile([bookmarkItem fileURLValue], bookmarked), "bookmark descriptor yields its file URL");
        check(sameFile([urlItem fileURLValue], plain), "file URL descriptor yields its URL");
        check([[NSAppleEventDescriptor descriptorWithInt32:7] fileURLValue] == nil, "integer descriptor has no file URL");

        OpenDocumentsHandler *handler = [[OpenDocumentsHandler alloc] init];
        [[NSAppleEventManager sharedAppleEventManager] setEventHandler:handler
            andSelector:@selector(openDocuments:withReply:) forEventClass:kCoreEventClass andEventID:kAEOpenDocuments];

        pid_t pid = getpid();
        NSAppleEventDescriptor *target = [NSAppleEventDescriptor descriptorWithDescriptorType:typeKernelProcessID
                                                                                        bytes:&pid length:sizeof(pid)];
        NSAppleEventDescriptor *event = [NSAppleEventDescriptor appleEventWithEventClass:kCoreEventClass
            eventID:kAEOpenDocuments targetDescriptor:target returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
        NSAppleEventDescriptor *list = [NSAppleEventDescriptor listDescriptor];
        [list insertDescriptor:bookmarkItem atIndex:1];
        [list insertDescriptor:urlItem atIndex:2];
        [event setParamDescriptor:list forKeyword:keyDirectObject];

        OSStatus status = AESendMessage([event aeDesc], NULL, kAENoReply, kAEDefaultTimeout);
        check(status == noErr, "open documents event reaches this process");
        check([handler.received count] == 2, "handler sees both documents");
        if ([handler.received count] == 2) {
            check(sameFile(handler.received[0], bookmarked), "handler reads the bookmarked document as a file URL");
            check(sameFile(handler.received[1], plain), "handler reads the file URL document");
        }

        [[NSFileManager defaultManager] removeItemAtPath:directory error:NULL];
    }

    printf("%s\n", failures ? "FAIL" : "ALL PASSED");
    return failures ? 1 : 0;
}
