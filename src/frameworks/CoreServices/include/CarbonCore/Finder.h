#ifndef CARBONCORE_FINDER_H
#define CARBONCORE_FINDER_H

// Finder flags, the fdFlags/finderFlags field of a file's or folder's Finder information
enum {
	kIsOnDesk = 0x0001,
	kColor = 0x000E,
	kIsShared = 0x0040,
	kHasNoINITs = 0x0080,
	kHasBeenInited = 0x0100,
	kHasCustomIcon = 0x0400,
	kIsStationery = 0x0800,
	kNameLocked = 0x1000,
	kHasBundle = 0x2000,
	kIsInvisible = 0x4000,
	kIsAlias = 0x8000
};

#endif
