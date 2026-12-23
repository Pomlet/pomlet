#import <AppKit/AppKit.h>
#include <stdio.h>

// Binding names as the Cocoa Bindings Reference lists them; print job style hints as AppKit's
// reference maps them to Core Printing's preset graphics types, "All" and "None" in PMDefinitions.h.
int main(void) {
    @autoreleasepool {
        struct { NSString *constant; NSString *value; } cases[] = {
            {NSDocumentEditedBinding, @"documentEdited"},
            {NSAlignmentBinding, @"alignment"},
            {NSFontBinding, @"font"},
            {NSFontSizeBinding, @"fontSize"},
            {NSTextColorBinding, @"textColor"},
            {NSSortDescriptorsBinding, @"sortDescriptors"},
            {NSSelectionIndexPathsBinding, @"selectionIndexPaths"},
            {NSManagedObjectContextBinding, @"managedObjectContext"},
            {NSMaxValueBinding, @"maxValue"},
            {NSValueURLBinding, @"valueURL"},
            {NSRowHeightBinding, @"rowHeight"},
            {NSPrintAllPresetsJobStyleHint, @"All"},
            {NSPrintNoPresetsJobStyleHint, @"None"},
        };
        int failures = 0;
        for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++) {
            if (![cases[i].constant isEqualToString:cases[i].value]) {
                fprintf(stderr, "CONSTANTS FAIL %s is %s\n", cases[i].value.UTF8String,
                        cases[i].constant.UTF8String);
                failures++;
            }
        }
        if (failures)
            return 1;
        puts("CONSTANTS PASS");
    }
    return 0;
}
