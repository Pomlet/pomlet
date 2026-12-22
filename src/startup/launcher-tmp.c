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

#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "launcher-tmp.h"

static bool plainAbsolutePath(const char* path)
{
	size_t length;

	if (path == NULL || path[0] != '/')
		return false;
	length = strlen(path);
	if (length > PATH_MAX / 2)
		return false;
	for (const char* c = path; *c; c++)
	{
		if ((unsigned char) *c < 0x20 || *c == 0x7f)
			return false;
	}
	for (const char* c = path; *c; )
	{
		const char* end = strchr(c + 1, '/');
		size_t part = end ? (size_t) (end - (c + 1)) : strlen(c + 1);

		if ((part == 1 && c[1] == '.') || (part == 2 && c[1] == '.' && c[2] == '.'))
			return false;
		if (!end)
			break;
		c = end;
	}
	return true;
}

bool launcherTmpDirAcceptable(const char* path, uid_t uid)
{
	struct stat st;
	int fd;
	bool ok;

	if (!plainAbsolutePath(path))
		return false;
	fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
	if (fd < 0)
		return false;
	ok = fstat(fd, &st) == 0 && S_ISDIR(st.st_mode) && st.st_uid == uid
		&& ((st.st_mode & (S_IWGRP | S_IWOTH)) == 0);
	close(fd);
	return ok;
}

const char* launcherChooseTmpDir(const char* tmpdirEnv, const char* buildDefault, uid_t uid)
{
	if (tmpdirEnv != NULL && launcherTmpDirAcceptable(tmpdirEnv, uid))
		return tmpdirEnv;
	if (buildDefault != NULL && buildDefault[0] != '\0' && launcherTmpDirAcceptable(buildDefault, uid))
		return buildDefault;
	return NULL;
}

bool launcherLinkPrefixTmp(const char* prefix, const char* dir)
{
	char target[PATH_MAX], current[PATH_MAX];
	struct stat st;
	int prefixFd, privateFd;
	bool ok = false;

	if (!plainAbsolutePath(dir) || snprintf(target, sizeof(target), "/Volumes/SystemRoot%s", dir) >= (int) sizeof(target))
		return false;

	prefixFd = open(prefix, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
	if (prefixFd < 0)
		return false;
	privateFd = openat(prefixFd, "private", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
	close(prefixFd);
	if (privateFd < 0)
		return false;

	if (fstatat(privateFd, "tmp", &st, AT_SYMLINK_NOFOLLOW) == 0)
	{
		if (S_ISLNK(st.st_mode))
		{
			ssize_t got = readlinkat(privateFd, "tmp", current, sizeof(current) - 1);

			if (got > 0 && (size_t) got == strlen(target) && memcmp(current, target, got) == 0)
			{
				close(privateFd);
				return true;
			}
			if (unlinkat(privateFd, "tmp", 0) != 0)
				goto done;
		}
		else if (S_ISDIR(st.st_mode))
		{
			// only an empty directory, which is what an unused prefix has
			if (unlinkat(privateFd, "tmp", AT_REMOVEDIR) != 0)
				goto done;
		}
		else
			goto done;
	}
	ok = symlinkat(target, privateFd, "tmp") == 0;
done:
	close(privateFd);
	return ok;
}

static bool openPrefixDirNoFollow(int* fd, const char* rel)
{
	char copy[PATH_MAX];
	char* saveptr = NULL;

	if (snprintf(copy, sizeof(copy), "%s", rel) >= (int) sizeof(copy))
		return false;
	for (char* part = strtok_r(copy, "/", &saveptr); part != NULL; part = strtok_r(NULL, "/", &saveptr))
	{
		int next = openat(*fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);

		close(*fd);
		*fd = next;
		if (next < 0)
			return false;
	}
	return true;
}

// Creates the last component of rel in the prefix when it is missing and its parent, found without
// following links, is a directory owned by uid; *fd is then the new directory. A directory missing
// from the prefix shows the read-only copy of the installed system tree, which nobody can write to.
static bool createPrefixDir(const char* prefix, const char* rel, uid_t uid, int* fd)
{
	char parent[PATH_MAX];
	const char* name = strrchr(rel, '/');
	struct stat st;
	int parentFd;

	if (name == NULL || snprintf(parent, sizeof(parent), "%.*s", (int) (name - rel), rel) >= (int) sizeof(parent))
		return false;
	name++;
	parentFd = open(prefix, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
	if (parentFd < 0 || !openPrefixDirNoFollow(&parentFd, parent))
		return false;
	if (fstat(parentFd, &st) != 0 || st.st_uid != uid || mkdirat(parentFd, name, 01777) != 0)
	{
		close(parentFd);
		return false;
	}
	*fd = openat(parentFd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
	close(parentFd);
	return *fd >= 0;
}

int launcherEnsureSharedTmpModes(const char* prefix, uid_t uid)
{
	static const char* const dirs[] = { "private/tmp", "private/var/tmp", "var/tmp" };
	int changed = 0;

	for (size_t i = 0; i < sizeof(dirs) / sizeof(dirs[0]); i++)
	{
		struct stat st;
		int fd = open(prefix, O_RDONLY | O_DIRECTORY | O_CLOEXEC);

		if (fd < 0)
			return changed;
		if (!openPrefixDirNoFollow(&fd, dirs[i]) && !createPrefixDir(prefix, dirs[i], uid, &fd))
			continue;
		if (fstat(fd, &st) == 0 && st.st_uid == uid && (st.st_mode & 07777) != 01777
			&& fchmod(fd, 01777) == 0)
			changed++;
		close(fd);
	}
	return changed;
}

// Opens a directory of the prefix, found without following links, if it is owned by uid.
static int openOwnedPrefixDir(const char* prefix, const char* rel, uid_t uid)
{
	struct stat st;
	int fd = open(prefix, O_RDONLY | O_DIRECTORY | O_CLOEXEC);

	if (fd < 0 || !openPrefixDirNoFollow(&fd, rel))
		return -1;
	if (fstat(fd, &st) != 0 || st.st_uid != uid)
	{
		close(fd);
		return -1;
	}
	return fd;
}

bool launcherNoteHostBoot(const char* prefix, const char* bootId, uid_t uid)
{
	char recorded[128];
	const char* recordName = strrchr(LAUNCHER_HOST_BOOT_RECORD, '/') + 1;
	const char* flagName = strrchr(LAUNCHER_SAME_HOST_BOOT_FLAG, '/') + 1;
	size_t length = strlen(bootId);
	bool same = false;
	int dbFd, runFd, fd;

	dbFd = openOwnedPrefixDir(prefix, "private/var/db", uid);
	runFd = openOwnedPrefixDir(prefix, "private/var/run", uid);
	if (dbFd < 0 || runFd < 0)
	{
		if (runFd >= 0)
			unlinkat(runFd, flagName, 0);
		goto out;
	}

	fd = length > 0 && length < sizeof(recorded) ? openat(dbFd, recordName, O_RDONLY | O_NOFOLLOW | O_CLOEXEC) : -1;
	if (fd >= 0)
	{
		ssize_t got = read(fd, recorded, sizeof(recorded));

		same = got == (ssize_t) length && memcmp(recorded, bootId, length) == 0;
		close(fd);
	}

	if (same)
	{
		fd = openat(runFd, flagName, O_WRONLY | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0644);
		same = fd >= 0;
		if (fd >= 0)
			close(fd);
		goto out;
	}

	unlinkat(runFd, flagName, 0);
	if (length == 0 || length >= sizeof(recorded))
	{
		unlinkat(dbFd, recordName, 0);
		goto out;
	}
	fd = openat(dbFd, recordName, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, 0644);
	if (fd >= 0)
	{
		if (write(fd, bootId, length) != (ssize_t) length)
			unlinkat(dbFd, recordName, 0);
		close(fd);
	}

out:
	if (dbFd >= 0)
		close(dbFd);
	if (runFd >= 0)
		close(runFd);
	return same;
}
