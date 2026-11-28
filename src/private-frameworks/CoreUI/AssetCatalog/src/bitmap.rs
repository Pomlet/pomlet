//! dmp2 bitmap streams inside CELM bodies, and bottom-origin crops.
//! Written from docs/coreui-lossless-bitmaps.md and
//! docs/coreui-method2-predictors.md.

use alloc::vec;
use alloc::vec::Vec;

use zerocopy::little_endian::{U16, U32};
use zerocopy::{FromBytes, Immutable, KnownLayout, Unaligned};

/// Input, output and reconstruction workspace budget.
const LIMIT: usize = 1 << 20;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum Error {
    InvalidArgument = 1,
    Truncated,
    Malformed,
    Unsupported,
    LimitExceeded,
    DecodeFailed,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum Format {
    Ga8 = 2,
    Bgra8 = 4,
}

impl Format {
    pub fn from_channels(channels: u32) -> Option<Format> {
        match channels {
            2 => Some(Format::Ga8),
            4 => Some(Format::Bgra8),
            _ => None,
        }
    }

    pub fn channels(self) -> usize {
        self as usize
    }
}

/// Top-first rows of tightly packed pixels.
#[derive(Clone)]
pub struct Bitmap {
    pub width: u32,
    pub height: u32,
    pub format: Format,
    pub pixels: Vec<u8>,
}

/// Which dmp2 methods a caller accepts.
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Methods {
    Lossless,
    All,
}

/// The CELM body: a 16-byte wrapper, then the 16-byte dmp2 header.
#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Header {
    version: U32,
    channels: U32,
    length: U32,
    reserved: U32,
    magic: [u8; 4],
    method: u8,
    method_version: u8,
    encoding: u8,
    stream_channels: u8,
    width: U16,
    height: U16,
    /// The stream length, or for palettes the entry count and entry size.
    extra: [u8; 4],
}

const PREDICTOR: u8 = 2;
const LOSSLESS: u8 = 3;
const PALETTE: u8 = 4;

/// Bytes of a `width` x `height` bitmap, if it fits the budget.
fn size(width: u32, height: u32, format: Format) -> Option<usize> {
    let bytes = (width as usize).checked_mul(height as usize)?.checked_mul(format.channels())?;
    (bytes <= LIMIT).then_some(bytes)
}

/// Decodes a `channels`-channel bitmap of the expected geometry.
pub fn decode(body: &[u8], width: u32, height: u32, channels: u32, methods: Methods) -> Result<Bitmap, Error> {
    if body.len() > LIMIT {
        return Err(Error::LimitExceeded);
    }
    let Ok((header, stream)) = Header::ref_from_prefix(body) else { return Err(Error::Truncated) };
    if stream.len() < 4 {
        return Err(Error::Truncated);
    }
    let format = Format::from_channels(channels).ok_or(Error::Unsupported)?;
    if width == 0 || height == 0 {
        return Err(Error::InvalidArgument);
    }
    let output = size(width, height, format).ok_or(Error::LimitExceeded)?;

    let channels = format.channels();
    if header.version.get() != 1 || header.channels.get() as usize != channels || header.reserved.get() != 0 {
        return Err(Error::Unsupported);
    }
    if header.length.get() as usize != body.len() - 16 || &header.magic != b"dmp2" {
        return Err(Error::Malformed);
    }
    let accepted = match methods {
        Methods::Lossless => header.method == LOSSLESS,
        Methods::All => matches!(header.method, PREDICTOR | LOSSLESS | PALETTE),
    };
    if !accepted || header.method_version != 1 || header.encoding != 10 || header.stream_channels as usize != channels {
        return Err(Error::Unsupported);
    }
    if u32::from(header.width.get()) != width || u32::from(header.height.get()) != height {
        return Err(Error::Malformed);
    }

    let pixels = match header.method {
        PALETTE => palette(header, stream, output, format)?,
        PREDICTOR => {
            check_stream_length(header, stream)?;
            let layout = Planes::new(width, height, format)?;
            let expanded = lzfse(stream, layout.expanded)?;
            layout.reconstruct(&expanded).ok_or(Error::Malformed)?
        }
        _ => {
            check_stream_length(header, stream)?;
            lzfse(stream, output)?
        }
    };
    Ok(Bitmap { width, height, format, pixels })
}

fn check_stream_length(header: &Header, stream: &[u8]) -> Result<(), Error> {
    match u32::from_le_bytes(header.extra) as usize == stream.len() {
        true => Ok(()),
        false => Err(Error::Malformed),
    }
}

/// Method 4: BGRA entries, then a length-prefixed LZFSE stream of 8-bit indices.
fn palette(header: &Header, stream: &[u8], output: usize, format: Format) -> Result<Vec<u8>, Error> {
    let [count_low, count_high, entry_size, padding] = header.extra;
    let count = usize::from(u16::from_le_bytes([count_low, count_high]));
    if format != Format::Bgra8 || usize::from(entry_size) != format.channels() || padding != 0 {
        return Err(Error::Unsupported);
    }
    if count == 0 || count > 256 {
        return Err(Error::Malformed);
    }

    let (entries, rest) = stream.split_at_checked(count * 4).ok_or(Error::Truncated)?;
    let (length, compressed) = U32::ref_from_prefix(rest).map_err(|_| Error::Truncated)?;
    if length.get() as usize != compressed.len() {
        return Err(Error::Malformed);
    }
    let pixels = output / 4;
    if pixels > LIMIT - output {
        return Err(Error::LimitExceeded);
    }

    let indices = lzfse(compressed, pixels)?;
    let mut bytes = Vec::with_capacity(output);
    for &index in &indices {
        let start = usize::from(index) * 4;
        bytes.extend_from_slice(entries.get(start..start + 4).ok_or(Error::Malformed)?);
    }
    Ok(bytes)
}

unsafe extern "C" {
    /// Decodes one complete LZFSE stream into `destination`, which has room
    /// for `expected + 1` bytes; true only when it yields exactly `expected`.
    fn oriel_asset_lzfse_decode_exact(destination: *mut u8, expected: usize, source: *const u8, length: usize) -> bool;
}

fn lzfse(source: &[u8], expected: usize) -> Result<Vec<u8>, Error> {
    let mut output = vec![0; expected + 1];
    // SAFETY: both buffers are valid for the lengths passed.
    let exact = unsafe { oriel_asset_lzfse_decode_exact(output.as_mut_ptr(), expected, source.as_ptr(), source.len()) };
    if !exact {
        return Err(Error::DecodeFailed);
    }
    output.truncate(expected);
    Ok(output)
}

/// Method 2 layout: an alpha plane, one predictor per row, then high and
/// low/sign residual planes, zero-padded to 16 bytes.
struct Planes {
    width: usize,
    height: usize,
    format: Format,
    expanded: usize,
}

impl Planes {
    fn new(width: u32, height: u32, format: Format) -> Result<Planes, Error> {
        let (width, height) = (width as usize, height as usize);
        let residuals = format.channels() - 1;
        let pixels = width * height;
        let per_pixel = 1 + 2 * residuals;
        if pixels > (LIMIT - height - 15) / per_pixel {
            return Err(Error::LimitExceeded);
        }
        let expanded = (pixels * per_pixel + height).next_multiple_of(16);
        // Two rows of i32 residuals, the previous and the current one.
        let workspace = width * residuals * 2 * size_of::<i32>();
        if workspace > LIMIT - expanded {
            return Err(Error::LimitExceeded);
        }
        Ok(Planes { width, height, format, expanded })
    }

    fn reconstruct(&self, data: &[u8]) -> Option<Vec<u8>> {
        let (width, height) = (self.width, self.height);
        let channels = self.format.channels();
        let residuals = channels - 1;
        let pixels = width * height;
        let plane = pixels * residuals;

        let (alpha, rest) = data.split_at(pixels);
        let (predictors, rest) = rest.split_at(height);
        let (high, rest) = rest.split_at(plane);
        let (low, padding) = rest.split_at(plane);
        if padding.iter().any(|&byte| byte != 0) {
            return None;
        }

        let mut output = vec![0; pixels * channels];
        let mut above = vec![0i32; width * residuals];
        let mut row = vec![0i32; width * residuals];
        for y in 0..height {
            let start = y * width * residuals;
            for (value, (&high, &low)) in row.iter_mut().zip(high[start..].iter().zip(&low[start..])) {
                *value = residual(high, low);
            }
            predict(predictors[y], &mut row, &above, residuals)?;

            let alpha = &alpha[y * width..][..width];
            let pixels = output[y * width * channels..][..width * channels].chunks_exact_mut(channels);
            for ((pixel, values), &alpha) in pixels.zip(row.chunks_exact(residuals)).zip(alpha) {
                match *values {
                    [gray] => pixel[0] = gray as u8,
                    [luma, orange, green] => pixel[..3].copy_from_slice(&bgr(luma, orange, green)),
                    _ => unreachable!(),
                }
                pixel[channels - 1] = alpha;
            }
            core::mem::swap(&mut above, &mut row);
        }
        Some(output)
    }
}

/// Values wrap modulo 2^16 and are interpreted as signed.
fn wrap(value: i32) -> i32 {
    i32::from(value as i16)
}

/// The low bit of the 16-bit code is the sign of its magnitude.
fn residual(high: u8, low: u8) -> i32 {
    let code = i32::from(u16::from_be_bytes([high, low]));
    if code & 1 == 1 { -(code >> 1) } else { code >> 1 }
}

/// Adds the row's prediction in place. `residuals` values make one pixel.
fn predict(predictor: u8, row: &mut [i32], above: &[i32], residuals: usize) -> Option<()> {
    match predictor {
        0 => {}
        1 => {
            add(&mut row[..residuals], &above[..residuals]);
            for i in (residuals..row.len()).step_by(residuals) {
                let left = i - residuals;
                // The first value decides for the whole pixel.
                let from_above = (above[i] - above[left]).abs() > (row[left] - above[left]).abs();
                for c in 0..residuals {
                    let prediction = if from_above { above[i + c] } else { row[left + c] };
                    row[i + c] = wrap(row[i + c] + prediction);
                }
            }
        }
        2 => {
            for i in residuals..row.len() {
                row[i] = wrap(row[i] + row[i - residuals]);
            }
        }
        3 => add(row, above),
        4 => {
            add(&mut row[..residuals], &above[..residuals]);
            for i in residuals..row.len() {
                // Rounds half up, with negative sums nudged toward zero first.
                let sum = row[i - residuals] + above[i] + 1;
                let average = (if sum < 0 { sum + 1 } else { sum }) >> 1;
                row[i] = wrap(row[i] + average);
            }
        }
        _ => return None,
    }
    Some(())
}

fn add(row: &mut [i32], above: &[i32]) {
    for (value, &above) in row.iter_mut().zip(above) {
        *value = wrap(*value + above);
    }
}

/// Inverts the luma/orange/green chroma transform into BGR bytes.
fn bgr(luma: i32, orange: i32, green: i32) -> [u8; 3] {
    let orange = wrap(orange * 2);
    let chroma = wrap(green * 2);
    let base = wrap(luma - chroma / 2);
    let green = wrap(base + chroma);
    let red = wrap(base - orange / 2);
    let blue = wrap(red + orange);
    [blue as u8, green as u8, red as u8]
}

/// A rectangle measured from the bitmap's bottom-left corner.
#[derive(Clone, Copy)]
#[repr(C)]
pub struct BottomOriginRect {
    pub x: u32,
    pub y: u32,
    pub width: u32,
    pub height: u32,
}

/// Copies `rect` out of top-first `pixels` of the given geometry.
pub fn crop(pixels: &[u8], width: u32, height: u32, format: Format, rect: BottomOriginRect) -> Result<Bitmap, Error> {
    if rect.width == 0 || rect.height == 0 {
        return Err(Error::InvalidArgument);
    }
    if size(width, height, format) != Some(pixels.len()) {
        return Err(Error::Malformed);
    }
    let fits = |offset: u32, length: u32, limit: u32| offset <= limit && length <= limit - offset;
    if !fits(rect.x, rect.width, width) || !fits(rect.y, rect.height, height) {
        return Err(Error::InvalidArgument);
    }

    let channels = format.channels();
    let top = (height - rect.y - rect.height) as usize;
    let mut output = Vec::with_capacity(rect.width as usize * rect.height as usize * channels);
    for row in pixels.chunks_exact(width as usize * channels).skip(top).take(rect.height as usize) {
        output.extend_from_slice(&row[rect.x as usize * channels..][..rect.width as usize * channels]);
    }
    Ok(Bitmap { width: rect.width, height: rect.height, format, pixels: output })
}
