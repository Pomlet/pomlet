// The protobuf wire format (https://protobuf.dev/programming-guides/encoding/)
// for Darling's ProtocolBuffer framework. A reader parses a caller's buffer up to a limit, which
// submessages narrow; it stops at the first malformed value and stays failed. A writer appends to
// its own buffer.

use std::slice;

pub const VARINT: u8 = 0;
pub const FIXED64: u8 = 1;
pub const LENGTH_DELIMITED: u8 = 2;
pub const START_GROUP: u8 = 3;
pub const END_GROUP: u8 = 4;
pub const FIXED32: u8 = 5;

// Groups nest by recursion when skipped; deeper input is rejected instead of exhausting the stack.
const MAX_GROUP_DEPTH: usize = 100;

pub struct Reader<'a> {
    data: &'a [u8],
    position: usize,
    limit: usize,
    error: bool,
}

impl<'a> Reader<'a> {
    pub fn new(data: &'a [u8]) -> Self {
        Self { data, position: 0, limit: data.len(), error: false }
    }

    pub fn has_more(&self) -> bool {
        !self.error && self.position < self.limit
    }

    pub fn has_error(&self) -> bool {
        self.error
    }

    fn take(&mut self, len: usize) -> Option<&'a [u8]> {
        if self.error || len > self.limit - self.position {
            self.error = true;
            return None;
        }

        let bytes = &self.data[self.position..self.position + len];
        self.position += len;
        Some(bytes)
    }

    pub fn varint(&mut self) -> u64 {
        let mut value = 0;
        for shift in (0..64).step_by(7) {
            let Some(&[byte]) = self.take(1) else {
                return 0;
            };

            value |= u64::from(byte & 0x7f) << shift;
            if byte & 0x80 == 0 {
                return value;
            }
        }

        self.error = true;
        0
    }

    pub fn fixed32(&mut self) -> u32 {
        self.take(4).and_then(|bytes| bytes.try_into().ok()).map_or(0, u32::from_le_bytes)
    }

    pub fn fixed64(&mut self) -> u64 {
        self.take(8).and_then(|bytes| bytes.try_into().ok()).map_or(0, u64::from_le_bytes)
    }

    /// A field's number and wire type. Field number 0 and wire types 6 and 7 are malformed.
    pub fn key(&mut self) -> (u32, u8) {
        let key = self.varint();
        let wire_type = (key & 7) as u8;
        match u32::try_from(key >> 3) {
            Ok(tag) if tag != 0 && wire_type <= FIXED32 && !self.error => (tag, wire_type),
            _ => {
                self.error = true;
                (0, 0)
            }
        }
    }

    pub fn bytes(&mut self) -> Option<&'a [u8]> {
        let len = self.varint();
        self.take(usize::try_from(len).unwrap_or(usize::MAX))
    }

    /// Limits reading to the length-delimited value at the position and returns the limit to restore.
    pub fn push_limit(&mut self) -> Option<usize> {
        let len = usize::try_from(self.varint()).unwrap_or(usize::MAX);
        if self.error || len > self.limit - self.position {
            self.error = true;
            return None;
        }

        let outer = self.limit;
        self.limit = self.position + len;
        Some(outer)
    }

    /// Moves past the rest of the limited value and restores the outer limit.
    pub fn pop_limit(&mut self, outer: usize) {
        self.position = self.limit;
        self.limit = outer.clamp(self.limit, self.data.len());
    }

    pub fn skip(&mut self, tag: u32, wire_type: u8) -> bool {
        self.skip_value(tag, wire_type, 0);
        !self.error
    }

    fn skip_value(&mut self, tag: u32, wire_type: u8, depth: usize) {
        match wire_type {
            VARINT => {
                self.varint();
            }
            FIXED64 => {
                self.take(8);
            }
            LENGTH_DELIMITED => {
                self.bytes();
            }
            FIXED32 => {
                self.take(4);
            }
            START_GROUP if depth < MAX_GROUP_DEPTH => loop {
                if !self.has_more() {
                    self.error = true;
                    return;
                }

                let (field, field_type) = self.key();
                if self.error {
                    return;
                }

                if field_type == END_GROUP {
                    self.error |= field != tag;
                    return;
                }
                self.skip_value(field, field_type, depth + 1);
            },
            _ => self.error = true,
        }
    }
}

#[derive(Default)]
pub struct Writer {
    data: Vec<u8>,
}

impl Writer {
    pub fn data(&self) -> &[u8] {
        &self.data
    }

    pub fn varint(&mut self, mut value: u64) {
        while value >= 0x80 {
            self.data.push(value as u8 | 0x80);
            value >>= 7;
        }
        self.data.push(value as u8);
    }

    pub fn key(&mut self, tag: u32, wire_type: u8) {
        self.varint(u64::from(tag) << 3 | u64::from(wire_type));
    }

    pub fn bytes(&mut self, bytes: &[u8]) {
        self.varint(bytes.len() as u64);
        self.data.extend_from_slice(bytes);
    }

    /// Starts a length-delimited field whose value is written next; returns its mark.
    pub fn open(&mut self, tag: u32) -> usize {
        self.key(tag, LENGTH_DELIMITED);
        self.data.len()
    }

    /// Prefixes everything written since open with its length.
    pub fn close(&mut self, mark: usize) {
        let mark = mark.min(self.data.len());
        let mut prefix = Writer::default();
        prefix.varint((self.data.len() - mark) as u64);
        self.data.splice(mark..mark, prefix.data);
    }
}

// The C interface. Every function takes a pointer from the matching _new function.

/// # Safety
/// bytes covers len bytes, or len is 0, and stays valid and unchanged until pomlet_pb_reader_free.
#[no_mangle]
pub unsafe extern "C" fn pomlet_pb_reader_new(bytes: *const u8, len: usize) -> *mut Reader<'static> {
    let data = if len == 0 || bytes.is_null() { &[] } else { unsafe { slice::from_raw_parts(bytes, len) } };
    Box::into_raw(Box::new(Reader::new(data)))
}

/// # Safety
/// reader is from pomlet_pb_reader_new and is not used afterwards; NULL is ignored.
#[no_mangle]
pub unsafe extern "C" fn pomlet_pb_reader_free(reader: *mut Reader<'static>) {
    if !reader.is_null() {
        drop(unsafe { Box::from_raw(reader) });
    }
}

macro_rules! reader_fn {
    ($name:ident($($arg:ident: $type:ty),*) -> $result:ty, $reader:ident => $body:expr) => {
        /// # Safety
        /// reader is from pomlet_pb_reader_new; pointer arguments are writable.
        #[no_mangle]
        pub unsafe extern "C" fn $name(reader: *mut Reader<'static>, $($arg: $type),*) -> $result {
            let $reader = unsafe { &mut *reader };
            $body
        }
    };
}

reader_fn!(pomlet_pb_reader_has_more() -> bool, reader => reader.has_more());
reader_fn!(pomlet_pb_reader_has_error() -> bool, reader => reader.has_error());
reader_fn!(pomlet_pb_read_varint() -> u64, reader => reader.varint());
reader_fn!(pomlet_pb_read_fixed32() -> u32, reader => reader.fixed32());
reader_fn!(pomlet_pb_read_fixed64() -> u64, reader => reader.fixed64());
reader_fn!(pomlet_pb_reader_skip(tag: u32, wire_type: u8) -> bool, reader => reader.skip(tag, wire_type));
reader_fn!(pomlet_pb_reader_pop_limit(outer: usize) -> (), reader => reader.pop_limit(outer));

reader_fn!(pomlet_pb_read_key(tag: *mut u32, wire_type: *mut u8) -> (), reader => {
    let (field, field_type) = reader.key();
    unsafe {
        *tag = field;
        *wire_type = field_type;
    }
});

// The value's bytes, inside the reader's buffer, or NULL when it is malformed.
reader_fn!(pomlet_pb_read_bytes(len: *mut usize) -> *const u8, reader => {
    let bytes = reader.bytes().unwrap_or_default();
    unsafe { *len = bytes.len() };
    if reader.has_error() { std::ptr::null() } else { bytes.as_ptr() }
});

reader_fn!(pomlet_pb_reader_push_limit(outer: *mut usize) -> bool, reader => match reader.push_limit() {
    Some(limit) => {
        unsafe { *outer = limit };
        true
    }
    None => false,
});

#[no_mangle]
pub extern "C" fn pomlet_pb_writer_new() -> *mut Writer {
    Box::into_raw(Box::default())
}

/// # Safety
/// writer is from pomlet_pb_writer_new and is not used afterwards; NULL is ignored.
#[no_mangle]
pub unsafe extern "C" fn pomlet_pb_writer_free(writer: *mut Writer) {
    if !writer.is_null() {
        drop(unsafe { Box::from_raw(writer) });
    }
}

macro_rules! writer_fn {
    ($name:ident($($arg:ident: $type:ty),*) $(-> $result:ty)?, $writer:ident => $body:expr) => {
        /// # Safety
        /// writer is from pomlet_pb_writer_new; pointer arguments cover their lengths.
        #[no_mangle]
        pub unsafe extern "C" fn $name(writer: *mut Writer, $($arg: $type),*) $(-> $result)? {
            let $writer = unsafe { &mut *writer };
            $body
        }
    };
}

writer_fn!(pomlet_pb_write_key(tag: u32, wire_type: u8), writer => writer.key(tag, wire_type));
writer_fn!(pomlet_pb_writer_open(tag: u32) -> usize, writer => writer.open(tag));
writer_fn!(pomlet_pb_writer_close(mark: usize), writer => writer.close(mark));

writer_fn!(pomlet_pb_write_varint_field(tag: u32, value: u64), writer => {
    writer.key(tag, VARINT);
    writer.varint(value);
});

writer_fn!(pomlet_pb_write_fixed32_field(tag: u32, value: u32), writer => {
    writer.key(tag, FIXED32);
    writer.data.extend_from_slice(&value.to_le_bytes());
});

writer_fn!(pomlet_pb_write_fixed64_field(tag: u32, value: u64), writer => {
    writer.key(tag, FIXED64);
    writer.data.extend_from_slice(&value.to_le_bytes());
});

writer_fn!(pomlet_pb_write_bytes_field(tag: u32, bytes: *const u8, len: usize), writer => {
    writer.key(tag, LENGTH_DELIMITED);
    writer.bytes(if len == 0 || bytes.is_null() { &[] } else { unsafe { slice::from_raw_parts(bytes, len) } });
});

// The written bytes, valid until the writer changes.
writer_fn!(pomlet_pb_writer_data(len: *mut usize) -> *const u8, writer => {
    unsafe { *len = writer.data.len() };
    writer.data.as_ptr()
});

#[cfg(test)]
mod tests {
    use super::*;

    // The encoding guide's examples: field 1 = 150, field 2 = "testing", and field 3 holding the first.
    const VARINT_150: &[u8] = &[0x08, 0x96, 0x01];
    const STRING_TESTING: &[u8] = &[0x12, 0x07, b't', b'e', b's', b't', b'i', b'n', b'g'];
    const SUBMESSAGE: &[u8] = &[0x1a, 0x03, 0x08, 0x96, 0x01];

    #[test]
    fn writes_the_guide_examples() {
        let mut writer = Writer::default();
        writer.key(1, VARINT);
        writer.varint(150);
        writer.key(2, LENGTH_DELIMITED);
        writer.bytes(b"testing");
        let mark = writer.open(3);
        writer.key(1, VARINT);
        writer.varint(150);
        writer.close(mark);
        assert_eq!(writer.data(), [VARINT_150, STRING_TESTING, SUBMESSAGE].concat());
    }

    #[test]
    fn reads_the_guide_examples() {
        let data = [VARINT_150, STRING_TESTING, SUBMESSAGE].concat();
        let mut reader = Reader::new(&data);
        assert_eq!(reader.key(), (1, VARINT));
        assert_eq!(reader.varint(), 150);
        assert_eq!(reader.key(), (2, LENGTH_DELIMITED));
        assert_eq!(reader.bytes(), Some(&b"testing"[..]));

        assert_eq!(reader.key(), (3, LENGTH_DELIMITED));
        let outer = reader.push_limit().unwrap();
        assert_eq!(reader.key(), (1, VARINT));
        assert_eq!(reader.varint(), 150);
        assert!(!reader.has_more());
        reader.pop_limit(outer);
        assert!(!reader.has_more() && !reader.has_error());
    }

    #[test]
    fn nests_and_skips_submessages() {
        let mut writer = Writer::default();
        let outer = writer.open(1);
        let inner = writer.open(2);
        writer.bytes(&[0; 200]);
        writer.close(inner);
        writer.close(outer);
        writer.key(3, VARINT);
        writer.varint(1);

        let mut reader = Reader::new(writer.data());
        assert_eq!(reader.key(), (1, LENGTH_DELIMITED));
        let limit = reader.push_limit().unwrap();
        reader.pop_limit(limit);
        assert_eq!(reader.key(), (3, VARINT));
        assert_eq!(reader.varint(), 1);
        assert!(!reader.has_more() && !reader.has_error());
    }

    #[test]
    fn negative_int32_is_ten_bytes() {
        let mut writer = Writer::default();
        writer.varint(-1i32 as i64 as u64);
        assert_eq!(writer.data().len(), 10);
        assert_eq!(Reader::new(writer.data()).varint() as i32, -1);
    }

    #[test]
    fn skips_every_wire_type() {
        let data = [
            &[0x08, 0x96, 0x01][..],
            &[0x11, 1, 2, 3, 4, 5, 6, 7, 8],
            &[0x1a, 0x02, 0xff, 0xff],
            &[0x23, 0x08, 0x01, 0x24],
            &[0x2d, 1, 2, 3, 4],
        ]
        .concat();
        let mut reader = Reader::new(&data);
        while reader.has_more() {
            let (tag, wire_type) = reader.key();
            assert!(reader.skip(tag, wire_type));
        }
        assert!(!reader.has_error());
    }

    #[test]
    fn rejects_malformed_input() {
        let cases: [&[u8]; 7] = [
            &[0x08],                          // truncated varint
            &[0x08, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01], // 11-byte varint
            &[0x12, 0x05, 0x01],              // length past the end
            &[0x00, 0x01],                    // field number 0
            &[0x0e, 0x01],                    // wire type 6
            &[0x0b, 0x08, 0x01, 0x14],        // group closed by another field number
            &[0x0c],                          // end group without a start
        ];
        for data in cases {
            let mut reader = Reader::new(data);
            let (tag, wire_type) = reader.key();
            if !reader.has_error() {
                reader.skip(tag, wire_type);
            }
            assert!(reader.has_error(), "{data:02x?}");
            assert!(!reader.has_more());
        }
    }

    #[test]
    fn rejects_submessages_past_their_parent() {
        let mut reader = Reader::new(&[0x0a, 0x05, 0x01]);
        reader.key();
        assert_eq!(reader.push_limit(), None);
        assert!(reader.has_error());
    }

    #[test]
    fn limits_group_depth() {
        let data = [0x0b].repeat(MAX_GROUP_DEPTH + 2);
        let mut reader = Reader::new(&data);
        let (tag, wire_type) = reader.key();
        assert!(!reader.skip(tag, wire_type));
    }
}
