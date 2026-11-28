// Imports this runtime does not implement yet bind to these entries. Swift functions get
// their own entry, which names itself on stderr when STUB_VERBOSE is set and otherwise behaves like the shared
// stub: it returns the registers it was called with. Data symbols alias the shared stub.
#ifndef APPINTENTS_COMPATIBILITY_STUB_H
#define APPINTENTS_COMPATIBILITY_STUB_H

void AppIntentsCompatibilityStub(void);

#define COMPATIBILITY_ALIAS(symbol) __asm__(".globl " symbol "\n" symbol " = _AppIntentsCompatibilityStub")

#ifdef __x86_64__
#define COMPATIBILITY_FUNCTION(symbol) __asm__(".text\n.globl " symbol "\n" symbol ":\n" \
    "leaq 1f(%rip), %r11\n" \
    "jmp _AppIntentsCompatibilityStubTrace\n" \
    "1: .asciz \"" symbol "\"")
#else
#define COMPATIBILITY_FUNCTION(symbol) COMPATIBILITY_ALIAS(symbol)
#endif

#endif
