// A print panel is shown application-modally: -[NSPrintPanel runModalWithPrintInfo:] and a print
// operation that shows its panel both present a visible modal window. Return accepts it and Escape
// cancels it. An accepted operation whose job is saved as a file writes one PDF page per page of the
// view; a cancelled operation writes nothing and reports failure. The print info's PrintCore session
// sends a job to that file, and a document begun on the session directly (as applications that draw
// their own pages do) is written there too.
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#include <assert.h>
#include <stdio.h>
#include <unistd.h>

@interface PanelKeyDriver : NSObject
@property(copy) NSString *key;
@property BOOL sawPanel;
@property BOOL timedOut;
@property NSTimeInterval deadline;
@end

@implementation PanelKeyDriver
- (void)tick:(NSTimer *)timer
{
    NSWindow *panel = NSApp.modalWindow;
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [timer invalidate];
        [NSApp abortModal];
    } else if (panel != nil && panel.isVisible) {
        _sawPanel = YES;
        [timer invalidate];
        NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0
            timestamp:0 windowNumber:panel.windowNumber context:nil characters:_key
            charactersIgnoringModifiers:_key isARepeat:NO keyCode:0];
        [panel sendEvent:event];
    }
}
@end

static PanelKeyDriver *pressWhenShown(NSString *key)
{
    PanelKeyDriver *driver = [[[PanelKeyDriver alloc] init] autorelease];
    driver.key = key;
    driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 20;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.05 target:driver selector:@selector(tick:)
        userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    return driver;
}

@interface PagesView : NSView
@end

@implementation PagesView
- (BOOL)knowsPageRange:(NSRangePointer)range
{
    *range = NSMakeRange(1, 3);
    return YES;
}

- (NSRect)rectForPage:(NSInteger)page
{
    return NSMakeRect(0, (page - 1) * 100, 200, 100);
}

- (void)drawRect:(NSRect)dirty
{
    [[NSColor blueColor] set];
    NSRectFill(NSInsetRect(dirty, 10, 10));
}
@end

static NSPrintInfo *fileJob(NSString *path)
{
    NSPrintInfo *info = [[[NSPrintInfo alloc] initWithDictionary:@{}] autorelease];
    info.paperSize = NSMakeSize(200, 100);
    info.topMargin = info.bottomMargin = info.leftMargin = info.rightMargin = 0;
    info.jobDisposition = NSPrintSaveJob;
    info.dictionary[NSPrintSavePath] = path;
    return info;
}

static size_t pdfPages(NSString *path)
{
    CGPDFDocumentRef document = CGPDFDocumentCreateWithURL((CFURLRef)[NSURL fileURLWithPath:path]);
    if (document == NULL)
        return 0;
    size_t pages = CGPDFDocumentGetNumberOfPages(document);
    CGPDFDocumentRelease(document);
    return pages;
}

static void checkPanel(NSString *key, NSInteger expected)
{
    NSPrintInfo *info = fileJob(@"/tmp/unused.pdf");
    PanelKeyDriver *driver = pressWhenShown(key);
    NSInteger result = [[NSPrintPanel printPanel] runModalWithPrintInfo:info];
    fprintf(stderr, "PANEL key=%d result=%ld shown=%d timedOut=%d\n", [key characterAtIndex:0], (long)result,
        driver.sawPanel, driver.timedOut);
    assert(driver.sawPanel && !driver.timedOut);
    assert(result == expected);
    assert(NSApp.modalWindow == nil);
}

static void checkOperation(NSString *directory, NSString *key, BOOL accepted)
{
    NSString *path = [directory stringByAppendingPathComponent:accepted ? @"accepted.pdf" : @"cancelled.pdf"];
    PagesView *view = [[[PagesView alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)] autorelease];
    NSPrintOperation *operation = [NSPrintOperation printOperationWithView:view printInfo:fileJob(path)];
    operation.showsPrintPanel = YES;
    operation.showsProgressPanel = NO;
    PanelKeyDriver *driver = pressWhenShown(key);
    BOOL ran = [operation runOperation];
    size_t pages = pdfPages(path);
    fprintf(stderr, "OPERATION accepted=%d ran=%d shown=%d pages=%zu\n", accepted, ran, driver.sawPanel, pages);
    assert(driver.sawPanel && !driver.timedOut);
    assert(ran == accepted);
    assert(pages == (accepted ? 3 : 0));
}

static void checkSession(NSString *directory)
{
    NSString *path = [directory stringByAppendingPathComponent:@"session.pdf"];
    NSPrintInfo *info = fileJob(path);
    PMPrintSession session = [info PMPrintSession];
    PMPrintSettings settings = [info PMPrintSettings];
    PMPageFormat format = [info PMPageFormat];
    PMDestinationType destination = kPMDestinationInvalid;
    CFURLRef location = NULL;
    assert(session != NULL && settings != NULL && format != NULL);
    assert(PMSessionGetDestinationType(session, settings, &destination) == noErr);
    assert(destination == kPMDestinationFile);
    assert(PMSessionCopyDestinationLocation(session, settings, &location) == noErr && location != NULL);
    assert([[(NSURL *)location path] isEqualToString:path]);
    CFRelease(location);

    assert(PMSessionBeginCGDocumentNoDialog(session, settings, format) == noErr);
    for (int page = 0; page < 2; page++) {
        CGContextRef context = NULL;
        assert(PMSessionBeginPageNoDialog(session, format, NULL) == noErr);
        assert(PMSessionGetCGGraphicsContext(session, &context) == noErr && context != NULL);
        CGContextSetRGBFillColor(context, 1, 0, 0, 1);
        CGContextFillRect(context, CGRectMake(10, 10, 50, 50));
        assert(PMSessionEndPageNoDialog(session) == noErr);
    }
    assert(PMSessionEndDocumentNoDialog(session) == noErr);
    size_t pages = pdfPages(path);
    fprintf(stderr, "SESSION pages=%zu\n", pages);
    assert(pages == 2);
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        [NSApp finishLaunching];
        char template[] = "/tmp/print-panel-XXXXXX";
        assert(mkdtemp(template) != NULL);
        NSString *directory = [NSString stringWithUTF8String:template];

        checkPanel(@"\r", NSModalResponseOK);
        checkPanel(@"\033", NSModalResponseCancel);
        checkOperation(directory, @"\r", YES);
        checkOperation(directory, @"\033", NO);
        checkSession(directory);

        [[NSFileManager defaultManager] removeItemAtPath:directory error:nil];
        printf("PASS\n");
    }
    return 0;
}
