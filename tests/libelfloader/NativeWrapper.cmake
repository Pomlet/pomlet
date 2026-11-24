# Preserve generated lifecycle code; replace only Mach-O assembly metadata.
file(READ "${INPUT}" source)
string(REGEX REPLACE "[^\n]*\\.symbol_resolver[^\n]*\n" "" source "${source}")
string(REGEX REPLACE "asm\\(\"\\.section __TEXT,__elfname[^\n]*\n" "" source "${source}")
file(WRITE "${OUTPUT}" "${source}\nconst char __elfname[] = \"${ELF_NAME}\";\n")
