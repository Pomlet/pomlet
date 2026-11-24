#import <AppKit/NSDocumentController.h>
#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

// Independent client declaration preserves the nontrivial two-pointer return ABI.
// These are Office compatibility selectors, not private API parity with Apple.
struct OrielFileOpenOperation {
    void *value;
    void *owner;
    OrielFileOpenOperation() : value(nullptr), owner(nullptr) {}
    OrielFileOpenOperation(const OrielFileOpenOperation &other)
        : value(other.value), owner(other.owner) {}
    ~OrielFileOpenOperation() {}
};

@interface NSDocumentController (OfficeFixture)
- (OrielFileOpenOperation)fileOpenUserOperation;
- (id)customOpenSettingForURL:(NSURL *)url key:(NSString *)key;
- (NSDictionary *)customOpenSettings;
- (void)resetCustomOpenSettingsForURL:(NSURL *)url;
- (void)setCustomOpenSetting:(id)value key:(NSString *)key forUrl:(NSURL *)url;
- (id)pendingDocument;
- (void)setPendingDocument:(id)document;
@end

static unsigned destroyed[5];
@interface Tracked : NSObject {
    unsigned _tag;
}
- (instancetype)initWithTag:(unsigned)tag;
@end
@implementation Tracked
- (instancetype)initWithTag:(unsigned)tag {
    if ((self = [super init])) _tag = tag;
    return self;
}
- (void)dealloc {
    destroyed[_tag]++;
    fprintf(stderr, "TRACKED DESTROY tag=%u count=%u\n", _tag, destroyed[_tag]);
    [super dealloc];
}
@end

@interface RetainedOwner : NSObject {
    Tracked *_child;
}
- (instancetype)initWithChild:(Tracked *)child;
- (Tracked *)child;
@end
@implementation RetainedOwner
- (instancetype)initWithChild:(Tracked *)child {
    if ((self = [super init])) _child = [child retain];
    return self;
}
- (Tracked *)child { return _child; }
- (void)dealloc {
    [_child release];
    [super dealloc];
}
@end

static void ordinary(NSDocumentController *controller) {
    NSURL *firstURL = [NSURL fileURLWithPath:@"/private/var/oriel-tests/office-category-first.docx"];
    NSURL *secondURL = [NSURL fileURLWithPath:@"/private/var/oriel-tests/office-category-second.docx"];
    assert([[controller customOpenSettings] count] == 0);
    NSAutoreleasePool *settingsPool = [[NSAutoreleasePool alloc] init];
    Tracked *first = [[Tracked alloc] initWithTag:0];
    [controller setCustomOpenSetting:first key:@"mode" forUrl:firstURL];
    [first release];
    assert(destroyed[0] == 0);
    assert([controller customOpenSettingForURL:firstURL key:@"mode"] != nil);
    assert([controller customOpenSettingForURL:secondURL key:@"mode"] == nil);
    [controller setCustomOpenSetting:@"other" key:@"mode" forUrl:secondURL];
    [controller setCustomOpenSetting:nil key:nil forUrl:firstURL];
    [controller setCustomOpenSetting:nil key:@"mode" forUrl:nil];
    assert([controller customOpenSettingForURL:nil key:@"mode"] == nil);
    assert([controller customOpenSettingForURL:firstURL key:nil] == nil);
    Tracked *second = [[Tracked alloc] initWithTag:1];
    [controller setCustomOpenSetting:second key:@"mode" forUrl:firstURL];
    [second release];
    assert(destroyed[1] == 0);
    [controller resetCustomOpenSettingsForURL:firstURL];
    assert([[controller customOpenSettingForURL:secondURL key:@"mode"] isEqual:@"other"]);
    [controller setCustomOpenSetting:nil key:@"mode" forUrl:secondURL];
    [controller resetCustomOpenSettingsForURL:nil];
    assert([[controller customOpenSettings] count] == 0);
    // Removed dictionaries can be held by autoreleased lookup results.
    [settingsPool drain];
    assert(destroyed[0] == 1 && destroyed[1] == 1);

    Tracked *pending = [[Tracked alloc] initWithTag:2];
    [controller setPendingDocument:pending];
    [pending release];
    assert(destroyed[2] == 0 && [controller pendingDocument] != nil);
    [controller setPendingDocument:[controller pendingDocument]];
    assert(destroyed[2] == 0);
    Tracked *replacement = [[Tracked alloc] initWithTag:3];
    [controller setPendingDocument:replacement];
    [replacement release];
    assert(destroyed[2] == 1 && destroyed[3] == 0);
    [controller setPendingDocument:nil];
    [controller setPendingDocument:nil];
    assert(destroyed[3] == 1 && [controller pendingDocument] == nil);

    NSMethodSignature *signature = [controller methodSignatureForSelector:@selector(fileOpenUserOperation)];
    assert(signature && signature.methodReturnLength == sizeof(OrielFileOpenOperation));
    assert(strcmp(signature.methodReturnType, "{OrielFileOpenOperation=^v^v}") == 0);
    for (unsigned index = 0; index < 16; ++index) {
        OrielFileOpenOperation operation = [controller fileOpenUserOperation];
        OrielFileOpenOperation copy(operation);
        assert(operation.value == nullptr && operation.owner == nullptr);
        assert(copy.value == nullptr && copy.owner == nullptr);
    }
    puts("OFFICE CATEGORIES PASS settings-isolation ownership remove-reset nil pending-replace-same-clear nontrivial-sret-copy");
}

static void borrowed(NSDocumentController *controller) {
    Tracked *child = [[Tracked alloc] initWithTag:4];
    RetainedOwner *owner = [[RetainedOwner alloc] initWithChild:child];
    [controller setPendingDocument:owner];
    [child release];
    [owner release];
    Tracked *borrowedChild = [(RetainedOwner *)[controller pendingDocument] child];
    assert(destroyed[4] == 0);
    [controller setPendingDocument:borrowedChild];
    assert(destroyed[4] == 0 && [controller pendingDocument] == borrowedChild);
    [controller setPendingDocument:nil];
    assert(destroyed[4] == 1);
    puts("PENDING BORROWED CHILD PASS old-owner-released child-preserved final-release");
}

int main(int argc, char **argv) {
    assert(argc == 2);
    @autoreleasepool {
        NSDocumentController *controller = [[NSDocumentController alloc] init];
        assert(controller);
        if (strcmp(argv[1], "ordinary") == 0) ordinary(controller);
        else { assert(strcmp(argv[1], "borrowed") == 0); borrowed(controller); }
        [controller release];
    }
    return 0;
}
