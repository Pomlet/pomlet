#import <OrielUTTypeBackend/OrielUTTypeBackend.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CoreServices/CoreServices.h>

static NSDictionary *declarationForIdentifier(NSString *identifier)
{
    CFDictionaryRef registered = UTTypeCopyDeclaration((CFStringRef)identifier);
    if (registered != NULL)
        return [(NSDictionary *)registered autorelease];

    return nil;
}

NSObject *OrielUTTypeCreateRegistered(NSString *identifier)
{
    NSDictionary *declaration = declarationForIdentifier(identifier);
    if (declaration == nil)
        return nil;

    NSString *canonical = [declaration objectForKey:(NSString *)kUTTypeIdentifierKey];
    return [[UTType importedTypeWithIdentifier:canonical ?: identifier] retain];
}

NSObject *OrielUTTypeCreateForExtension(NSString *extension, NSObject *supertype)
{
    CFArrayRef identifiers = UTTypeCreateAllIdentifiersForTag(kUTTagClassFilenameExtension,
        (CFStringRef)extension, NULL);
    UTType *result = nil;
    for (NSString *identifier in (NSArray *)identifiers) {
        if (UTTypeConformsTo((CFStringRef)identifier, (CFStringRef)[(UTType *)supertype identifier])) {
            result = [[UTType importedTypeWithIdentifier:identifier] retain];
            break;
        }
    }
    if (identifiers != NULL)
        CFRelease(identifiers);

    return result;
}

NSString *OrielUTTypeIdentifier(NSObject *type)
{
    return [(UTType *)type identifier];
}

BOOL OrielUTTypeConforms(NSObject *type, NSObject *supertype)
{
    return [(UTType *)type conformsToType:(UTType *)supertype];
}

NSObject *OrielUTTypeCreateConstant(NSString *identifier)
{
    return [[UTType importedTypeWithIdentifier:identifier] retain];
}
