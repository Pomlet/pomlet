// Guest test: NSFontCollection names, matching, shown collections and their
// notifications, mutable queries and archiving, per the AppKit documentation.
#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static NSFontDescriptor *familyQuery(NSString *family)
{
    return [NSFontDescriptor fontDescriptorWithFontAttributes:
            @{ NSFontFamilyAttribute: family }];
}

static BOOL allInFamily(NSArray *descriptors, NSString *family)
{
    for (NSFontDescriptor *descriptor in descriptors) {
        assert([descriptor isKindOfClass: [NSFontDescriptor class]]);
        if (![[descriptor objectForKey: NSFontFamilyAttribute] isEqual: family])
            return NO;
    }
    return YES;
}

int main(void)
{
    @autoreleasepool {
        NSArray *names = [NSFontCollection allFontCollectionNames];
        assert([names containsObject: NSFontCollectionAllFonts]);
        assert([names containsObject: NSFontCollectionFavorites]);

        NSArray *all = [[NSFontCollection fontCollectionWithName: NSFontCollectionAllFonts] matchingDescriptors];
        assert([all count] > 0);
        NSString *family = [[all objectAtIndex: 0] objectForKey: NSFontFamilyAttribute];
        assert(family != nil);
        assert([[NSFontCollection fontCollectionWithAllAvailableDescriptors] matchingDescriptors].count == [all count]);

        NSFontCollection *empty = [NSFontCollection fontCollectionWithDescriptors: @[]];
        assert([[empty matchingDescriptors] count] == 0);

        NSFontCollection *byFamily = [NSFontCollection fontCollectionWithDescriptors: @[familyQuery(family)]];
        NSArray *faces = [byFamily matchingDescriptors];
        assert([faces count] > 0 && [faces count] <= [all count] && allInFamily(faces, family));
        assert([[byFamily queryDescriptors] count] == 1);
        assert(allInFamily([[NSFontCollection fontCollectionWithAllAvailableDescriptors]
                matchingDescriptorsForFamily: family], family));

        NSMutableArray *changes = [NSMutableArray array];
        id observer = [[NSNotificationCenter defaultCenter]
                addObserverForName: NSFontCollectionDidChangeNotification object: nil queue: nil
                        usingBlock: ^(NSNotification *note) { [changes addObject: [note userInfo]]; }];

        NSError *error = nil;
        assert([NSFontCollection showFontCollection: byFamily withName: @"Test Family"
                                         visibility: NSFontCollectionVisibilityProcess error: &error]);
        assert([[NSFontCollection allFontCollectionNames] containsObject: @"Test Family"]);
        assert([[[NSFontCollection fontCollectionWithName: @"Test Family"] matchingDescriptors] count] == [faces count]);
        assert([NSFontCollection fontCollectionWithName: @"Test Family"
                                             visibility: NSFontCollectionVisibilityUser] == nil);

        assert([NSFontCollection renameFontCollectionWithName: @"Test Family"
                                                   visibility: NSFontCollectionVisibilityProcess
                                                       toName: @"Renamed" error: &error]);
        assert([NSFontCollection fontCollectionWithName: @"Test Family"] == nil);
        assert([NSFontCollection hideFontCollectionWithName: @"Renamed"
                                                 visibility: NSFontCollectionVisibilityProcess error: &error]);
        assert(![[NSFontCollection allFontCollectionNames] containsObject: @"Renamed"]);

        error = nil;
        assert(![NSFontCollection hideFontCollectionWithName: @"Renamed"
                                                  visibility: NSFontCollectionVisibilityProcess error: &error]);
        assert(error != nil);

        assert([changes count] == 3);
        assert([changes[0][NSFontCollectionActionKey] isEqual: NSFontCollectionWasShown]);
        assert([changes[1][NSFontCollectionActionKey] isEqual: NSFontCollectionWasRenamed]);
        assert([changes[1][NSFontCollectionOldNameKey] isEqual: @"Test Family"]);
        assert([changes[1][NSFontCollectionNameKey] isEqual: @"Renamed"]);
        assert([changes[2][NSFontCollectionActionKey] isEqual: NSFontCollectionWasHidden]);
        assert([changes[2][NSFontCollectionVisibilityKey] unsignedIntegerValue] == NSFontCollectionVisibilityProcess);
        [[NSNotificationCenter defaultCenter] removeObserver: observer];

        NSMutableFontCollection *mutable = [byFamily mutableCopy];
        assert([mutable isKindOfClass: [NSMutableFontCollection class]]);
        [mutable removeQueryForDescriptors: @[familyQuery(family)]];
        assert([[mutable queryDescriptors] count] == 0 && [[mutable matchingDescriptors] count] == 0);
        [mutable addQueryForDescriptors: @[familyQuery(family)]];
        assert([[mutable matchingDescriptors] count] == [faces count]);
        [mutable setExclusionDescriptors: @[familyQuery(family)]];
        assert([[mutable matchingDescriptors] count] == 0);

        NSFontCollection *frozen = [mutable copy];
        assert(![frozen isKindOfClass: [NSMutableFontCollection class]]);
        assert([[frozen exclusionDescriptors] count] == 1);

        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject: byFamily];
        NSFontCollection *restored = [NSKeyedUnarchiver unarchiveObjectWithData: archive];
        assert([[restored matchingDescriptors] count] == [faces count]);

        [frozen release];
        [mutable release];
    }
    printf("Font collections: PASS\n");
    return 0;
}
