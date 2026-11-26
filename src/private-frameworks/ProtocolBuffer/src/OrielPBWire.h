// the Rust wire-format core (wire/). Rust has a Darwin std only for x86_64; other
// slices get no readers or writers, so their PBDataReader and PBDataWriter initializers return nil.

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum {
	OrielPBVarint = 0,
	OrielPBFixed64 = 1,
	OrielPBLengthDelimited = 2,
	OrielPBStartGroup = 3,
	OrielPBEndGroup = 4,
	OrielPBFixed32 = 5,
};

typedef struct OrielPBReader OrielPBReader;
typedef struct OrielPBWriter OrielPBWriter;

#ifdef __x86_64__
OrielPBReader* oriel_pb_reader_new(const uint8_t* bytes, size_t len);
void oriel_pb_reader_free(OrielPBReader* reader);
bool oriel_pb_reader_has_more(OrielPBReader* reader);
bool oriel_pb_reader_has_error(OrielPBReader* reader);
void oriel_pb_read_key(OrielPBReader* reader, uint32_t* tag, uint8_t* type);
uint64_t oriel_pb_read_varint(OrielPBReader* reader);
uint32_t oriel_pb_read_fixed32(OrielPBReader* reader);
uint64_t oriel_pb_read_fixed64(OrielPBReader* reader);
const uint8_t* oriel_pb_read_bytes(OrielPBReader* reader, size_t* len);
bool oriel_pb_reader_push_limit(OrielPBReader* reader, size_t* outer);
void oriel_pb_reader_pop_limit(OrielPBReader* reader, size_t outer);
bool oriel_pb_reader_skip(OrielPBReader* reader, uint32_t tag, uint8_t type);

OrielPBWriter* oriel_pb_writer_new(void);
void oriel_pb_writer_free(OrielPBWriter* writer);
void oriel_pb_write_key(OrielPBWriter* writer, uint32_t tag, uint8_t type);
void oriel_pb_write_varint_field(OrielPBWriter* writer, uint32_t tag, uint64_t value);
void oriel_pb_write_fixed32_field(OrielPBWriter* writer, uint32_t tag, uint32_t value);
void oriel_pb_write_fixed64_field(OrielPBWriter* writer, uint32_t tag, uint64_t value);
void oriel_pb_write_bytes_field(OrielPBWriter* writer, uint32_t tag, const uint8_t* bytes, size_t len);
size_t oriel_pb_writer_open(OrielPBWriter* writer, uint32_t tag);
void oriel_pb_writer_close(OrielPBWriter* writer, size_t mark);
const uint8_t* oriel_pb_writer_data(OrielPBWriter* writer, size_t* len);
#else
// Unreachable without a reader or writer.
static inline OrielPBReader* oriel_pb_reader_new(const uint8_t* bytes, size_t len) { return NULL; }
static inline void oriel_pb_reader_free(OrielPBReader* reader) {}
static inline bool oriel_pb_reader_has_more(OrielPBReader* reader) { return false; }
static inline bool oriel_pb_reader_has_error(OrielPBReader* reader) { return true; }
static inline void oriel_pb_read_key(OrielPBReader* reader, uint32_t* tag, uint8_t* type) {}
static inline uint64_t oriel_pb_read_varint(OrielPBReader* reader) { return 0; }
static inline uint32_t oriel_pb_read_fixed32(OrielPBReader* reader) { return 0; }
static inline uint64_t oriel_pb_read_fixed64(OrielPBReader* reader) { return 0; }
static inline const uint8_t* oriel_pb_read_bytes(OrielPBReader* reader, size_t* len) { return NULL; }
static inline bool oriel_pb_reader_push_limit(OrielPBReader* reader, size_t* outer) { return false; }
static inline void oriel_pb_reader_pop_limit(OrielPBReader* reader, size_t outer) {}
static inline bool oriel_pb_reader_skip(OrielPBReader* reader, uint32_t tag, uint8_t type) { return false; }

static inline OrielPBWriter* oriel_pb_writer_new(void) { return NULL; }
static inline void oriel_pb_writer_free(OrielPBWriter* writer) {}
static inline void oriel_pb_write_key(OrielPBWriter* writer, uint32_t tag, uint8_t type) {}
static inline void oriel_pb_write_varint_field(OrielPBWriter* writer, uint32_t tag, uint64_t value) {}
static inline void oriel_pb_write_fixed32_field(OrielPBWriter* writer, uint32_t tag, uint32_t value) {}
static inline void oriel_pb_write_fixed64_field(OrielPBWriter* writer, uint32_t tag, uint64_t value) {}
static inline void oriel_pb_write_bytes_field(OrielPBWriter* writer, uint32_t tag, const uint8_t* bytes, size_t len) {}
static inline size_t oriel_pb_writer_open(OrielPBWriter* writer, uint32_t tag) { return 0; }
static inline void oriel_pb_writer_close(OrielPBWriter* writer, size_t mark) {}
static inline const uint8_t* oriel_pb_writer_data(OrielPBWriter* writer, size_t* len) { return NULL; }
#endif
