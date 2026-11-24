#import <Foundation/Foundation.h>

const void *ABGetSharedAddressBook(void)
{
	static NSDictionary *addressBook;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ addressBook = [[NSDictionary alloc] init]; });
	return addressBook;
}

CFArrayRef ABCopyArrayOfAllGroups(const void *addressBook)
{
	(void)addressBook;
	return CFArrayCreate(kCFAllocatorDefault, NULL, 0, &kCFTypeArrayCallBacks);
}

CFArrayRef ABCopyArrayOfAllPeople(const void *addressBook)
{
	(void)addressBook;
	return CFArrayCreate(kCFAllocatorDefault, NULL, 0, &kCFTypeArrayCallBacks);
}

const void *ABCopyRecordForUniqueId(const void *addressBook, CFStringRef uniqueID)
{
	(void)addressBook;
	(void)uniqueID;
	return NULL;
}

const void *ABGetMe(const void *addressBook)
{
	(void)addressBook;
	return NULL;
}

CFArrayRef ABGroupCopyArrayOfAllMembers(const void *group)
{
	(void)group;
	return CFArrayCreate(kCFAllocatorDefault, NULL, 0, &kCFTypeArrayCallBacks);
}

CFArrayRef ABGroupCopyArrayOfAllSubgroups(const void *group)
{
	(void)group;
	return CFArrayCreate(kCFAllocatorDefault, NULL, 0, &kCFTypeArrayCallBacks);
}

CFStringRef ABCreateFormattedAddressFromDictionary(const void *addressBook, CFDictionaryRef address)
{
	(void)addressBook;
	(void)address;
	return CFStringCreateCopy(kCFAllocatorDefault, CFSTR(""));
}

CFIndex ABMultiValueCount(const void *multiValue)
{
	if (!multiValue || CFGetTypeID(multiValue) != CFArrayGetTypeID())
		return 0;
	return CFArrayGetCount((CFArrayRef)multiValue);
}

CFTypeRef ABMultiValueCopyValueAtIndex(const void *multiValue, CFIndex index)
{
	if (!multiValue || CFGetTypeID(multiValue) != CFArrayGetTypeID() || index < 0 || index >= CFArrayGetCount((CFArrayRef)multiValue))
		return NULL;
	CFTypeRef value = CFArrayGetValueAtIndex((CFArrayRef)multiValue, index);
	return value ? CFRetain(value) : NULL;
}

CFStringRef ABMultiValueCopyLabelAtIndex(const void *multiValue, CFIndex index)
{
	(void)multiValue;
	(void)index;
	return NULL;
}

CFStringRef ABMultiValueCopyPrimaryIdentifier(const void *multiValue)
{
	(void)multiValue;
	return NULL;
}

CFIndex ABMultiValueIndexForIdentifier(const void *multiValue, CFStringRef identifier)
{
	(void)multiValue;
	(void)identifier;
	return kCFNotFound;
}

CFTypeRef ABRecordCopyValue(id record, CFStringRef property)
{
	if (!record || !property || ![record respondsToSelector:@selector(objectForKey:)])
		return NULL;
	id value = [record objectForKey:(NSString *)property];
	return value ? CFRetain((CFTypeRef)value) : NULL;
}
