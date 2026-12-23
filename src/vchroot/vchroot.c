#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>

extern int lkm_call(int nr, ...);
extern int __darling_vchroot(int dfd);

int main(int argc, const char** argv)
{
    if (argc < 3)
	{
		fprintf(stderr, "vchroot <dir> <binary> [args...]\n");
		return 1;
	}

	int dfd = open(argv[1], O_RDONLY | O_DIRECTORY);
	if (dfd == -1)
	{
		perror("open");
		return 1;
	}

	if (fchdir(dfd) == -1)
	{
		perror("fchdir");
		return 2;
	}

	if (__darling_vchroot(dfd) < 0)
	{
		perror("vchroot");
		return 3;
	}

	close(dfd);

	// The executable may live in the prefix or in the system root, so look for it as the guest sees it.
	if (access(argv[2], F_OK) != 0)
	{
		fprintf(stderr, "Target executable not found: %s\n", argv[2]);
		return 5;
	}

	// This is only needed for this binary and shouldn't be passed down
	unsetenv("DYLD_ROOT_PATH");

	// printf("Will execv %s\n", argv[2]);
	execv(argv[2], (char * const *) argv+2);
	perror("execv");

	return 4;
}

