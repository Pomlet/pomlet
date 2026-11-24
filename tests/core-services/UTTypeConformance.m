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
        addType(@"org.oriel.root", @[]);
        addType(@"org.oriel.left", @[@"org.oriel.root"]);
        addType(@"org.oriel.right", @[@"org.oriel.root"]);
        addType(@"org.oriel.leaf", @[@"org.oriel.left", @"org.oriel.right"]);
        addType(@"org.oriel.quote'leaf", @[@"org.oriel.leaf"]);
        addType(@"org.oriel.cycle-a", @[@"org.oriel.cycle-b"]);
        addType(@"org.oriel.cycle-b", @[@"ORG.ORIEL.CYCLE-A"]);
        checkParents(@"org.oriel.leaf", @[@"org.oriel.left", @"org.oriel.right"]);
        checkParents(@"ORG.ORIEL.ROOT", @[]);
        checkParents(@"org.oriel.unknown", nil);
        check(@"org.oriel.leaf", @"org.oriel.left", YES);
        check(@"org.oriel.leaf", @"org.oriel.root", YES);
        check(@"ORG.ORIEL.LEAF", @"ORG.ORIEL.ROOT", YES);
        check(@"org.oriel.root", @"org.oriel.leaf", NO);
        check(@"org.oriel.leaf", @"org.oriel.unknown", NO);
        check(@"org.oriel.quote'leaf", @"org.oriel.root", YES);
        check(@"org.oriel.cycle-a", @"org.oriel.root", NO);
        check(@"org.oriel.cycle-a", @"org.oriel.cycle-b", YES);
        check(@"org.oriel.unknown", @"ORG.ORIEL.UNKNOWN", YES);

        // A new imported declaration must affect the next call in this process.
        addType(@"org.oriel.cycle-b", @[@"org.oriel.root"]);
        check(@"org.oriel.cycle-a", @"org.oriel.root", YES);
        [registry inDatabase:^(FMDatabase *db) {
            assert(([db executeUpdate:@"DELETE FROM uti_conforms WHERE conforms_to=?", @"org.oriel.root"]));
        }];
        checkParents(@"org.oriel.left", @[]);
        check(@"org.oriel.leaf", @"org.oriel.root", NO);
        check(@"org.oriel.cycle-a", @"org.oriel.root", NO);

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
        addType((NSString *)word, @[@"org.oriel.root"]);
        [registry inDatabase:^(FMDatabase *db) {
            assert(([db executeUpdate:@"INSERT INTO uti_tag SELECT id,?,? FROM uti WHERE type_identifier=?",
                (NSString *)kUTTagClassFilenameExtension, @"orieldoc", (NSString *)word]));
        }];
        extensions = UTTypeCopyAllTagsWithClass(word, kUTTagClassFilenameExtension);
        assert([(NSArray *)extensions isEqualToArray:@[@"orieldoc"]]);
        CFRelease(extensions);
        assert(UTTypeConformsTo(word, CFSTR("org.oriel.root")));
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
