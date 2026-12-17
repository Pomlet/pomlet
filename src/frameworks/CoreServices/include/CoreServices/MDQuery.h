#ifndef _MDQUERY_H
#define _MDQUERY_H
#include <CoreFoundation/CFBase.h>
#include <CoreFoundation/CFString.h>
#include <CoreFoundation/CFArray.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef CFTypeRef MDQueryRef;

extern CFStringRef kMDQueryDidFinishNotification;
extern CFStringRef kMDQueryDidUpdateNotification;
extern CFStringRef kMDQueryUpdateAddedItems;
extern CFStringRef kMDQueryUpdateChangedItems;
extern CFStringRef kMDQueryUpdateRemovedItems;
extern CFStringRef kMDQueryProgressNotification;

// Orders two results by their values of the query's sorting attributes, in order.
typedef CFComparisonResult (*MDQuerySortComparatorFunction)(const CFTypeRef attrs1[], const CFTypeRef attrs2[], void *context);

MDQueryRef MDQueryCreate(CFAllocatorRef allocator, CFStringRef queryString, CFArrayRef valueListAttrs, CFArrayRef sortingAttrs);

void MDQueryDisableUpdates(MDQueryRef query);

void MDQueryEnableUpdates(MDQueryRef query);

Boolean MDQueryExecute(MDQueryRef query, CFOptionFlags optionFlags);

void * MDQueryGetAttributeValueOfResultAtIndex(MDQueryRef query, CFStringRef name, CFIndex idx);

const void * MDQueryGetResultAtIndex(MDQueryRef query, CFIndex idx);

CFIndex MDQueryGetResultCount(MDQueryRef query);

void MDQuerySetSearchScope(MDQueryRef query, CFArrayRef scopeDirectories, OptionBits scopeOptions);

void MDQueryStop(MDQueryRef query);

CFArrayRef MDQueryCopySortingAttributes(MDQueryRef query);

void MDQuerySetSortComparator(MDQueryRef query, MDQuerySortComparatorFunction comparator, void *context);

#if __BLOCKS__
void MDQuerySetSortComparatorBlock(MDQueryRef query, CFComparisonResult (^comparator)(const CFTypeRef attrs1[], const CFTypeRef attrs2[]));
#endif



#ifdef __cplusplus
}
#endif

#endif

