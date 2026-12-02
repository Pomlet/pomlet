// The Rust wire-format core (wire/). Rust has a Darwin std only for x86_64; other
// slices get no readers or writers, so their PBDataReader and PBDataWriter initializers return nil.

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum {
	PomletPBVarint = 0,
	PomletPBFixed64 = 1,
	PomletPBLengthDelimited = 2,
	PomletPBStartGroup = 3,
	PomletPBEndGroup = 4,
	PomletPBFixed32 = 5,
};

typedef struct PomletPBReader PomletPBReader;
typedef struct PomletPBWriter PomletPBWriter;

#ifdef __x86_64__
PomletPBReader* pomlet_pb_reader_new(const uint8_t* bytes, size_t len);
void pomlet_pb_reader_free(PomletPBReader* reader);
bool pomlet_pb_reader_has_more(PomletPBReader* reader);
bool pomlet_pb_reader_has_error(PomletPBReader* reader);
void pomlet_pb_read_key(PomletPBReader* reader, uint32_t* tag, uint8_t* type);
uint64_t pomlet_pb_read_varint(PomletPBReader* reader);
uint32_t pomlet_pb_read_fixed32(PomletPBReader* reader);
uint64_t pomlet_pb_read_fixed64(PomletPBReader* reader);
const uint8_t* pomlet_pb_read_bytes(PomletPBReader* reader, size_t* len);
bool pomlet_pb_reader_push_limit(PomletPBReader* reader, size_t* outer);
void pomlet_pb_reader_pop_limit(PomletPBReader* reader, size_t outer);
bool pomlet_pb_reader_skip(PomletPBReader* reader, uint32_t tag, uint8_t type);

PomletPBWriter* pomlet_pb_writer_new(void);
void pomlet_pb_writer_free(PomletPBWriter* writer);
void pomlet_pb_write_key(PomletPBWriter* writer, uint32_t tag, uint8_t type);
void pomlet_pb_write_varint_field(PomletPBWriter* writer, uint32_t tag, uint64_t value);
void pomlet_pb_write_fixed32_field(PomletPBWriter* writer, uint32_t tag, uint32_t value);
void pomlet_pb_write_fixed64_field(PomletPBWriter* writer, uint32_t tag, uint64_t value);
void pomlet_pb_write_bytes_field(PomletPBWriter* writer, uint32_t tag, const uint8_t* bytes, size_t len);
size_t pomlet_pb_writer_open(PomletPBWriter* writer, uint32_t tag);
void pomlet_pb_writer_close(PomletPBWriter* writer, size_t mark);
const uint8_t* pomlet_pb_writer_data(PomletPBWriter* writer, size_t* len);
#else
// Unreachable without a reader or writer.
static inline PomletPBReader* pomlet_pb_reader_new(const uint8_t* bytes, size_t len) { return NULL; }
static inline void pomlet_pb_reader_free(PomletPBReader* reader) {}
static inline bool pomlet_pb_reader_has_more(PomletPBReader* reader) { return false; }
static inline bool pomlet_pb_reader_has_error(PomletPBReader* reader) { return true; }
static inline void pomlet_pb_read_key(PomletPBReader* reader, uint32_t* tag, uint8_t* type) {}
static inline uint64_t pomlet_pb_read_varint(PomletPBReader* reader) { return 0; }
static inline uint32_t pomlet_pb_read_fixed32(PomletPBReader* reader) { return 0; }
static inline uint64_t pomlet_pb_read_fixed64(PomletPBReader* reader) { return 0; }
static inline const uint8_t* pomlet_pb_read_bytes(PomletPBReader* reader, size_t* len) { return NULL; }
static inline bool pomlet_pb_reader_push_limit(PomletPBReader* reader, size_t* outer) { return false; }
static inline void pomlet_pb_reader_pop_limit(PomletPBReader* reader, size_t outer) {}
static inline bool pomlet_pb_reader_skip(PomletPBReader* reader, uint32_t tag, uint8_t type) { return false; }

static inline PomletPBWriter* pomlet_pb_writer_new(void) { return NULL; }
static inline void pomlet_pb_writer_free(PomletPBWriter* writer) {}
static inline void pomlet_pb_write_key(PomletPBWriter* writer, uint32_t tag, uint8_t type) {}
static inline void pomlet_pb_write_varint_field(PomletPBWriter* writer, uint32_t tag, uint64_t value) {}
static inline void pomlet_pb_write_fixed32_field(PomletPBWriter* writer, uint32_t tag, uint32_t value) {}
static inline void pomlet_pb_write_fixed64_field(PomletPBWriter* writer, uint32_t tag, uint64_t value) {}
static inline void pomlet_pb_write_bytes_field(PomletPBWriter* writer, uint32_t tag, const uint8_t* bytes, size_t len) {}
static inline size_t pomlet_pb_writer_open(PomletPBWriter* writer, uint32_t tag) { return 0; }
static inline void pomlet_pb_writer_close(PomletPBWriter* writer, size_t mark) {}
static inline const uint8_t* pomlet_pb_writer_data(PomletPBWriter* writer, size_t* len) { return NULL; }
#endif
