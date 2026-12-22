/*
 * This file is part of Darling.
 *
 * Copyright (C) 2026 Lubos Dolezel
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Darling is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with Darling.  If not, see <http://www.gnu.org/licenses/>.
 */

// sysctl(3): when the data changes often, the size reported for a NULL oldp is rounded up so that a call made
// shortly afterwards fits. ps(1) relies on it: it sizes its buffer once, then lists the processes while the
// rest of its pipeline starts. Here a few processes start between the size query and the listing.

#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/wait.h>
#include <unistd.h>

#define NSTARTED 6

int main(void)
{
	int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
	pid_t kids[NSTARTED];
	int failures = 0;

	size_t len = 0;
	if (sysctl(mib, 4, NULL, &len, NULL, 0) != 0)
	{
		printf("FAIL: size query: %s\n", strerror(errno));
		return 1;
	}

	for (int i = 0; i < NSTARTED; i++)
	{
		kids[i] = fork();
		if (kids[i] == 0)
		{
			for (;;)
				pause();
		}
	}

	struct kinfo_proc* procs = malloc(len);
	if (sysctl(mib, 4, procs, &len, NULL, 0) != 0)
	{
		printf("FAIL: listing with the queried size after %d processes started: %s\n", NSTARTED, strerror(errno));
		failures++;
	}
	else
	{
		size_t count = len / sizeof(struct kinfo_proc);
		for (int i = 0; i < NSTARTED; i++)
		{
			int found = 0;
			for (size_t j = 0; j < count; j++)
				found |= procs[j].kp_proc.p_pid == kids[i];
			if (!found)
			{
				printf("FAIL: started process %d missing from the listing\n", kids[i]);
				failures++;
			}
		}
	}

	for (int i = 0; i < NSTARTED; i++)
	{
		kill(kids[i], SIGKILL);
		waitpid(kids[i], NULL, 0);
	}
	free(procs);

	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
