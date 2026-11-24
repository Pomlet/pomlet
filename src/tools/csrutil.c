/*
 * This file is part of Darling.
 *
 * Copyright (C) 2026 Darling developers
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

// Reports the System Integrity Protection configuration that csr_get_active_config()
// returns, i.e. the `csr-active-config` darlingserver holds (by default what `csrutil disable` sets).
// Word for Mac starts this tool with -[NSTask launch], which raises when the executable is missing.
// Changing the configuration needs the Recovery OS on macOS, which Darling does not have.

#include <sys/csr.h>
#include <stdio.h>
#include <string.h>

static const struct {
	csr_config_t flag;
	const char* name;
} protections[] = {
	{ CSR_ALLOW_APPLE_INTERNAL, "Apple Internal" },
	{ CSR_ALLOW_UNTRUSTED_KEXTS, "Kext Signing" },
	{ CSR_ALLOW_UNRESTRICTED_FS, "Filesystem Protections" },
	{ CSR_ALLOW_TASK_FOR_PID, "Debugging Restrictions" },
	{ CSR_ALLOW_UNRESTRICTED_DTRACE, "DTrace Restrictions" },
	{ CSR_ALLOW_UNRESTRICTED_NVRAM, "NVRAM Protections" },
	{ CSR_ALLOW_ANY_RECOVERY_OS, "BaseSystem Verification" },
	{ CSR_ALLOW_UNAUTHENTICATED_ROOT, "Authenticated Root Requirement" },
};

static int status(void) {
	csr_config_t config;
	if (csr_get_active_config(&config) != 0) {
		perror("csrutil: csr_get_active_config");
		return 1;
	}

	csr_config_t allowed = config & CSR_VALID_FLAGS;
	if (allowed == 0) {
		printf("System Integrity Protection status: enabled.\n");
		return 0;
	}
	if ((allowed & CSR_DISABLE_FLAGS) == CSR_DISABLE_FLAGS) {
		printf("System Integrity Protection status: disabled.\n");
		return 0;
	}

	printf("System Integrity Protection status: unknown (Custom Configuration).\n\nConfiguration:\n");
	for (size_t i = 0; i < sizeof(protections) / sizeof(protections[0]); i++) {
		int disabled = (allowed & protections[i].flag) != 0;
		// Apple Internal is a permission, the rest are restrictions.
		if (protections[i].flag == CSR_ALLOW_APPLE_INTERNAL)
			disabled = !disabled;
		printf("\t%s: %s\n", protections[i].name, disabled ? "disabled" : "enabled");
	}
	printf("\nThis is an unsupported configuration, likely to break in the future and leave your machine in an unknown state.\n");
	return 0;
}

int main(int argc, char** argv) {
	if (argc == 2 && strcmp(argv[1], "status") == 0)
		return status();

	if (argc >= 2 && (strcmp(argv[1], "enable") == 0 || strcmp(argv[1], "disable") == 0 || strcmp(argv[1], "clear") == 0)) {
		fprintf(stderr, "csrutil: This tool needs to be executed from Recovery OS.\n");
		return 1;
	}

	fprintf(stderr, "usage: csrutil <command>\nAvailable commands:\n    status\n        Display the current configuration.\n");
	return argc == 1 ? 0 : 1;
}
