#include <assert.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <elfcalls.h>

struct elf_calls* _elfcalls;
static int opens, closes, lookups, value;
static int concurrent, recursive, missing, null_open;
static int active[4];
static pthread_barrier_t barrier;
void* __elf_get_owned_variable(void);

static void* open_owned(const char* name)
{
    assert(name[0] != '\0');
    int index = __atomic_fetch_add(&opens, 1, __ATOMIC_RELAXED);
    assert(index < 4);
    __atomic_store_n(&active[index], 1, __ATOMIC_RELEASE);

    if (recursive && index == 0)
        assert(__elf_get_owned_variable() == &value);
    if (concurrent) {
        int status = pthread_barrier_wait(&barrier);
        assert(status == 0 || status == PTHREAD_BARRIER_SERIAL_THREAD);
    }

    return null_open ? NULL : &active[index];
}

static void* symbol_owned(void* handle, const char* name)
{
    int* entry = handle;
    assert(entry >= active && entry < active + 4);
    assert(__atomic_load_n((int*)handle, __ATOMIC_ACQUIRE) == 1);
    assert(!strcmp(name, "owned_function") || !strcmp(name, "owned_variable"));
    return &value;
}

static int close_owned(void* handle)
{
    int* entry = handle;
    assert(entry >= active && entry < active + 4);
    assert(__atomic_exchange_n((int*)handle, 0, __ATOMIC_ACQ_REL) == 1);
    __atomic_add_fetch(&closes, 1, __ATOMIC_RELAXED);
    return 0;
}

static struct elf_calls table = {
    .dlopen_fatal = open_owned,
    .dlsym_fatal = symbol_owned,
    .dlclose_fatal = close_owned,
};

static struct elf_calls* get_table(void)
{
    return missing == 2 ? NULL : &table;
}

static void halt_owned(const char* message)
{
    fputs(message, stderr);
    fputc('\n', stderr);
    _Exit(86);
}

int _dyld_func_lookup(const char* name, void** output)
{
    if (!strcmp(name, "__dyld_halt")) {
        *output = (void*)halt_owned;
        return 1;
    }

    assert(!strcmp(name, "__dyld_get_elfcalls"));
    __atomic_add_fetch(&lookups, 1, __ATOMIC_RELAXED);
    *output = missing == 1 ? NULL : (void*)get_table;
    return *output != NULL;
}

#include "wrapper.native.c"

static void* first_access(void* unused)
{
    (void)unused;
    return __elf_get_owned_variable();
}

int main(int argc, char** argv)
{
    assert(argc == 2);
    assert(opens == 0 && _elfcalls == NULL);

    if (!strcmp(argv[1], "unused")) {
        destructor();
        assert(opens == 0 && closes == 0 && lookups == 0);
    } else if (!strcmp(argv[1], "sequential")) {
        assert(owned_function() == &value);
        assert(__elf_get_owned_variable() == &value);
        assert(opens == 1 && closes == 0 && lookups == 1);
        destructor();
        destructor();
        assert(closes == 1);
    } else if (!strcmp(argv[1], "concurrent")) {
        _elfcalls = &table;
        concurrent = 1;
        assert(pthread_barrier_init(&barrier, NULL, 2) == 0);
        pthread_t a, b;
        assert(pthread_create(&a, NULL, first_access, NULL) == 0);
        assert(pthread_create(&b, NULL, first_access, NULL) == 0);
        void* result_a;
        void* result_b;
        assert(pthread_join(a, &result_a) == 0);
        assert(pthread_join(b, &result_b) == 0);
        assert(result_a == &value && result_b == &value);
        assert(opens == 2 && opens - closes == 1);
        destructor();
        destructor();
        assert(opens == closes);
        assert(pthread_barrier_destroy(&barrier) == 0);
    } else if (!strcmp(argv[1], "recursive")) {
        recursive = 1;
        assert(__elf_get_owned_variable() == &value);
        assert(opens == 2 && opens - closes == 1);
        destructor();
        destructor();
        assert(opens == closes);
    } else {
        assert(!strcmp(argv[1], "missing-getter") ||
            !strcmp(argv[1], "missing-table") || !strcmp(argv[1], "null-open"));
        missing = !strcmp(argv[1], "missing-getter") ? 1 :
            !strcmp(argv[1], "missing-table") ? 2 : 0;
        null_open = !strcmp(argv[1], "null-open");
        __elf_get_owned_variable();
        assert(0 && "failure must halt");
    }

    printf("%s PASS opens=%d closes=%d\n", argv[1], opens, closes);
    return 0;
}
