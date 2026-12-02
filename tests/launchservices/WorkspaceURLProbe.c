#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    const char *expected = argc > 1 ? argv[1] : "inherited-ok";
    const char *value = getenv("POMLET_URL_TEST_ENV");
    if (value == NULL || strcmp(value, expected) != 0)
        return 4;
    char executable[4096];
    uint32_t capacity = sizeof(executable);
    if (_NSGetExecutablePath(executable, &capacity) != 0)
        return 2;
    char marker[4120];
    snprintf(marker, sizeof(marker), "%s.launched", executable);
    FILE *file = fopen(marker, "w");
    if (file == NULL)
        return 3;
    fputs("actual disposable application execution\n", file);
    fclose(file);
    return 0;
}
