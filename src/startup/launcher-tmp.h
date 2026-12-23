/*
This file is part of Darling.

Copyright (C) 2026 Lubos Dolezel

Darling is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

Darling is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#ifndef _LAUNCHER_TMP_H
#define _LAUNCHER_TMP_H

#include <stdbool.h>
#include <sys/types.h>

// The guest's /private/tmp on Android hosts.
//
// An Android application's prefix is in its files directory (/data/data/<package>/files/...), and the
// directory meant for temporary files is its cache directory next to it, which differs per application;
// under Termux it is $PREFIX/tmp. So nothing fixed can name it. The launcher takes the directory it
// was started with in TMPDIR, or else the one named at build time, and links the prefix's /private/tmp
// to it (through the host root every prefix links in as /Volumes/SystemRoot).
//
// All of this runs with the invoking user's ids (also when the launcher is setuid root) on paths the
// user controls: a directory is accepted only if, opened without following a final link, it is a
// directory owned by the user that nobody else can write to, and the prefix's entries are changed
// relative to descriptors without following links.

// Whether path names a directory the guest may use as its temporary directory: absolute, without
// control characters, "." or ".." components; a directory owned by uid, not writable by group or
// others, found without following a link as the last component.
bool launcherTmpDirAcceptable(const char* path, uid_t uid);

// The directory to use: tmpdirEnv (the launcher's TMPDIR, may be NULL) if acceptable, else
// buildDefault (may be NULL or empty) if acceptable. Returns NULL if neither is.
const char* launcherChooseTmpDir(const char* tmpdirEnv, const char* buildDefault, uid_t uid);

// Makes <prefix>/private/tmp a link to /Volumes/SystemRoot<dir>. An existing link is replaced and an
// empty directory is replaced by the link; anything else (a directory with contents, a file) is left
// alone and false is returned. Nothing outside the prefix's own private directory is touched.
bool launcherLinkPrefixTmp(const char* prefix, const char* dir);

// The shared temporary directories of the guest (/private/tmp, /private/var/tmp and /var/tmp) are
// world-writable with the sticky bit (01777) on macOS, so that every user can create files there but
// only delete their own. A prefix made by an older launcher or install has copies of them that are
// 0755, which stops a process from writing there, and a prefix without one shows the read-only copy
// of the installed system tree. Sets the mode 01777 on each of those that exists in the prefix as a
// real directory (no link is followed, so an Android link to the host's temporary directory is left
// alone) and is owned by uid, and creates a missing one with that mode in a parent owned by uid.
// Returns the number of directories changed or created. Meant for a prefix with no running container.
int launcherEnsureSharedTmpModes(const char* prefix, uid_t uid);

// macOS empties /private/tmp at boot, and launchctl does so when the container starts. The launcher
// stops the container when its last application quits, which is not a boot, so files in /private/tmp
// would vanish between two runs of an application. The launcher owns the host's facts, so it decides
// whether this start is a new boot: the host's boot id is kept in the prefix, and a start under the
// same host boot leaves LAUNCHER_SAME_HOST_BOOT_FLAG in the prefix, which launchctl consumes and then
// keeps /private/tmp. Paths are relative to the prefix; the flag's guest path is the same with a
// leading slash.
#define LAUNCHER_HOST_BOOT_RECORD "private/var/db/darling.host-boot-id"
#define LAUNCHER_SAME_HOST_BOOT_FLAG "private/var/run/darling.same-host-boot"

// Compares bootId (the host's, without a trailing newline) with the one recorded in the prefix. If they
// match, creates the flag and returns true. Otherwise removes the flag, records bootId and returns
// false, also when the prefix lacks private/var/db or private/var/run, so that launchctl empties
// /private/tmp as at a boot. Links in the prefix are not followed. Meant for a prefix with no running
// container, with the ids of the prefix owner uid.
bool launcherNoteHostBoot(const char* prefix, const char* bootId, uid_t uid);

#endif
