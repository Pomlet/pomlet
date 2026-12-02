#import <Foundation/Foundation.h>
#import <CoreServices/CoreServices.h>
#import <fmdb/FMDatabaseQueue.h>
#include <assert.h>
#include <stdio.h>

extern CFArrayRef UTTypeCopyParentIdentifiers(CFStringRef identifier);

static FMDatabaseQueue *registry;

// Link the production UTType implementation against an isolated registry.
FMDatabaseQueue *getDatabaseQueue(void) { return registry; }
NSString *escape(NSString *value) {
    return [value stringByReplacingOccurrencesOfString:@"'" withString:@"''"];
}

static void addType(NSString *identifier, NSArray *parents) {
    [registry inDatabase:^(FMDatabase *db) {
        assert(([db executeUpdate:@"INSERT INTO uti(type_identifier) VALUES (?)", identifier]));
        NSNumber *typeID = [NSNumber numberWithLongLong:[db lastInsertRowId]];
        for (NSString *parent in parents)
            assert(([db executeUpdate:@"INSERT INTO uti_conforms(uti,conforms_to) VALUES (?,?)", typeID, parent]));
    }];
}

static void check(NSString *identifier, NSString *parent, BOOL expected) {
    BOOL actual = UTTypeConformsTo((CFStringRef)identifier, (CFStringRef)parent);
    if (actual != expected) {
        fprintf(stderr, "CONFORMANCE FAIL %s -> %s expected=%d actual=%d\n",
            identifier.UTF8String, parent.UTF8String, expected, actual);
        abort();
    }
}

static void checkParents(NSString *identifier, NSArray *expected) {
    CFArrayRef result = UTTypeCopyParentIdentifiers((CFStringRef)identifier);
    assert(expected ? [(NSArray *)result isEqualToArray:expected] : result == NULL);
    if (result)
        CFRelease(result);
}

int main(void) {
    @autoreleasepool {
        registry = [[FMDatabaseQueue databaseQueueWithPath:@":memory:"] retain];
        assert(registry);
        [registry inDatabase:^(FMDatabase *db) {
            assert(([db executeUpdate:@"CREATE TABLE uti(id INTEGER PRIMARY KEY,type_identifier TEXT COLLATE NOCASE,description TEXT)"]));
            assert(([db executeUpdate:@"CREATE INDEX uti_ident_index ON uti(type_identifier)"]));
            assert(([db executeUpdate:@"CREATE TABLE uti_conforms(uti INTEGER,conforms_to TEXT COLLATE NOCASE)"]));
            assert(([db executeUpdate:@"CREATE INDEX uti_parent_index ON uti_conforms(uti)"]));
            assert(([db executeUpdate:@"CREATE TABLE uti_tag(uti INTEGER,tag TEXT,value TEXT COLLATE NOCASE)"]));
            assert(([db executeUpdate:@"CREATE TABLE uti_icon(uti INTEGER,file TEXT)"]));
        }];
        addType(@"org.pomlet.root", @[]);
        addType(@"org.pomlet.left", @[@"org.pomlet.root"]);
        addType(@"org.pomlet.right", @[@"org.pomlet.root"]);
        addType(@"org.pomlet.leaf", @[@"org.pomlet.left", @"org.pomlet.right"]);
        addType(@"org.pomlet.quote'leaf", @[@"org.pomlet.leaf"]);
        addType(@"org.pomlet.cycle-a", @[@"org.pomlet.cycle-b"]);
        addType(@"org.pomlet.cycle-b", @[@"ORG.POMLET.CYCLE-A"]);
        checkParents(@"org.pomlet.leaf", @[@"org.pomlet.left", @"org.pomlet.right"]);
        checkParents(@"ORG.POMLET.ROOT", @[]);
        checkParents(@"org.pomlet.unknown", nil);
        check(@"org.pomlet.leaf", @"org.pomlet.left", YES);
        check(@"org.pomlet.leaf", @"org.pomlet.root", YES);
        check(@"ORG.POMLET.LEAF", @"ORG.POMLET.ROOT", YES);
        check(@"org.pomlet.root", @"org.pomlet.leaf", NO);
        check(@"org.pomlet.leaf", @"org.pomlet.unknown", NO);
        check(@"org.pomlet.quote'leaf", @"org.pomlet.root", YES);
        check(@"org.pomlet.cycle-a", @"org.pomlet.root", NO);
        check(@"org.pomlet.cycle-a", @"org.pomlet.cycle-b", YES);
        check(@"org.pomlet.unknown", @"ORG.POMLET.UNKNOWN", YES);

        // A new imported declaration must affect the next call in this process.
        addType(@"org.pomlet.cycle-b", @[@"org.pomlet.root"]);
        check(@"org.pomlet.cycle-a", @"org.pomlet.root", YES);
        [registry inDatabase:^(FMDatabase *db) {
            assert(([db executeUpdate:@"DELETE FROM uti_conforms WHERE conforms_to=?", @"org.pomlet.root"]));
        }];
        checkParents(@"org.pomlet.left", @[]);
        check(@"org.pomlet.leaf", @"org.pomlet.root", NO);
        check(@"org.pomlet.cycle-a", @"org.pomlet.root", NO);

        CFStringRef word = CFSTR("org.openxmlformats.wordprocessingml.document");
        CFArrayRef extensions = UTTypeCopyAllTagsWithClass(word, kUTTagClassFilenameExtension);
        assert([(NSArray *)extensions containsObject:@"docx"]);
        CFRelease(extensions);
        assert(UTTypeIsDeclared(word));
        assert(UTTypeConformsTo(word, CFSTR("public.data")));
        CFDictionaryRef declaration = UTTypeCopyDeclaration(word);
        assert([[(NSDictionary *)declaration objectForKey:(NSString *)kUTTypeIdentifierKey]
            isEqualToString:(NSString *)word]);
        CFRelease(declaration);
        CFArrayRef identifiers = UTTypeCreateAllIdentifiersForTag(kUTTagClassFilenameExtension,
            CFSTR("DOCX"), CFSTR("public.data"));
        assert([(NSArray *)identifiers containsObject:(NSString *)word]);
        CFRelease(identifiers);
        assert(UTTypeCreateAllIdentifiersForTag(kUTTagClassFilenameExtension,
            CFSTR("docx"), CFSTR("public.directory")) == NULL);

        // Registered declarations override builtins and stay live between calls.
        addType((NSString *)word, @[@"org.pomlet.root"]);
        [registry inDatabase:^(FMDatabase *db) {
            assert(([db executeUpdate:@"INSERT INTO uti_tag SELECT id,?,? FROM uti WHERE type_identifier=?",
                (NSString *)kUTTagClassFilenameExtension, @"pomletdoc", (NSString *)word]));
        }];
        extensions = UTTypeCopyAllTagsWithClass(word, kUTTagClassFilenameExtension);
        assert([(NSArray *)extensions isEqualToArray:@[@"pomletdoc"]]);
        CFRelease(extensions);
        assert(UTTypeConformsTo(word, CFSTR("org.pomlet.root")));
        assert(!UTTypeConformsTo(word, CFSTR("public.data")));
        assert(UTTypeCreateAllIdentifiersForTag(kUTTagClassFilenameExtension, CFSTR("docx"), NULL) == NULL);
        [registry inDatabase:^(FMDatabase *db) {
            assert(([db executeUpdate:@"DELETE FROM uti WHERE type_identifier=?", (NSString *)word]));
        }];
        assert(UTTypeConformsTo(word, CFSTR("public.data")));
        extensions = UTTypeCopyAllTagsWithClass(word, kUTTagClassFilenameExtension);
        assert([(NSArray *)extensions containsObject:@"docx"]);
        CFRelease(extensions);
        [registry close];
        [registry release];
        registry = nil;
        assert(UTTypeConformsTo(word, CFSTR("public.data")));
        puts("UTTYPE CONFORMANCE PASS graph+cycle+case+live-registry+builtin-fallback+tags+override+offline");
    }
}
