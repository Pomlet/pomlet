//! The C ABI declared in `oriel_asset_catalog.h`.
//!
//! Functions return 0 or an error code and write outputs only on success.

use alloc::boxed::Box;
use core::{ptr, slice};

use crate::Error;
use crate::bitmap::{self, Bitmap, BottomOriginRect, Format, Methods};
use crate::catalog::{Appearance, Catalog, Raster};

#[repr(C)]
pub struct CRaster {
    scale_hundredths: u32,
    format: u32,
    width: u32,
    height: u32,
    pixels: *mut u8,
    length: usize,
}

impl CRaster {
    fn new(scale_hundredths: u32, bitmap: Bitmap) -> CRaster {
        let pixels = Box::into_raw(bitmap.pixels.into_boxed_slice());
        CRaster {
            scale_hundredths,
            format: bitmap.format as u32,
            width: bitmap.width,
            height: bitmap.height,
            length: pixels.len(),
            pixels: pixels.cast(),
        }
    }
}

impl From<Raster> for CRaster {
    fn from(raster: Raster) -> CRaster {
        CRaster::new(raster.scale_hundredths, raster.bitmap)
    }
}

/// # Safety
/// `pointer` is valid for `length` bytes or `length` is 0.
unsafe fn bytes<'a>(pointer: *const u8, length: usize) -> &'a [u8] {
    match length {
        0 => &[],
        _ => unsafe { slice::from_raw_parts(pointer, length) },
    }
}

fn status<T>(result: Result<T, impl Into<u32>>, write: impl FnOnce(T)) -> u32 {
    match result {
        Ok(value) => {
            write(value);
            0
        }
        Err(error) => error.into(),
    }
}

impl From<Error> for u32 {
    fn from(error: Error) -> u32 {
        error as u32
    }
}

impl From<bitmap::Error> for u32 {
    fn from(error: bitmap::Error) -> u32 {
        error as u32
    }
}

/// # Safety
/// `archive` is valid for `length` bytes and `output` for a write.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn oriel_car_open(archive: *const u8, length: usize, output: *mut *mut Catalog) -> u32 {
    let archive = unsafe { bytes(archive, length) };
    status(Catalog::open(archive), |catalog| unsafe { output.write(Box::into_raw(Box::new(catalog))) })
}

/// # Safety
/// `catalog` came from `oriel_car_open` and is not used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn oriel_car_free(catalog: *mut Catalog) {
    drop(unsafe { Box::from_raw(catalog) });
}

/// # Safety
/// `catalog` is open, `name` is valid for `length` bytes and `output` for
/// four writes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn oriel_car_color(
    catalog: *const Catalog,
    name: *const u8,
    length: usize,
    dark: bool,
    output: *mut f64,
) -> u32 {
    let (catalog, name) = unsafe { (&*catalog, bytes(name, length)) };
    let appearance = if dark { Appearance::DarkAqua } else { Appearance::Default };
    status(catalog.color(name, appearance), |rgba| unsafe { ptr::copy_nonoverlapping(rgba.as_ptr(), output, 4) })
}

/// Writes the 1x and then the 2x raster, whichever exist.
///
/// # Safety
/// `catalog` is open and not used concurrently, `name` is valid for `length`
/// bytes, `output` for two writes and `count` for one.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn oriel_car_representations(
    catalog: *mut Catalog,
    name: *const u8,
    length: usize,
    output: *mut CRaster,
    count: *mut usize,
) -> u32 {
    let (catalog, name) = unsafe { (&mut *catalog, bytes(name, length)) };
    status(catalog.representations(name), |rasters| unsafe {
        count.write(rasters.len());
        for (i, raster) in rasters.into_iter().enumerate() {
            output.add(i).write(raster.into());
        }
    })
}

/// # Safety
/// As for `oriel_car_representations`, with `output` valid for one write.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn oriel_car_representation(
    catalog: *mut Catalog,
    name: *const u8,
    length: usize,
    scale_hundredths: u32,
    output: *mut CRaster,
) -> u32 {
    let (catalog, name) = unsafe { (&mut *catalog, bytes(name, length)) };
    status(catalog.representation(name, scale_hundredths), |raster| unsafe { output.write(raster.into()) })
}

/// # Safety
/// `raster` was written by this library and its pixels are not used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn oriel_car_raster_free(raster: *mut CRaster) {
    let raster = unsafe { &mut *raster };
    drop(unsafe { Box::from_raw(ptr::slice_from_raw_parts_mut(raster.pixels, raster.length)) });
    raster.pixels = ptr::null_mut();
    raster.length = 0;
}

/// Decodes a CELM body; `all_methods` also accepts predictor and palette streams.
///
/// # Safety
/// `body` is valid for `length` bytes or null, and `output` for a write.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn oriel_car_decode_dmp2(
    body: *const u8,
    length: usize,
    width: u32,
    height: u32,
    channels: u32,
    all_methods: bool,
    output: *mut CRaster,
) -> u32 {
    if body.is_null() {
        return bitmap::Error::InvalidArgument.into();
    }
    let body = unsafe { bytes(body, length) };
    let methods = if all_methods { Methods::All } else { Methods::Lossless };
    let result = bitmap::decode(body, width, height, channels, methods);
    status(result, |bitmap| unsafe { output.write(CRaster::new(0, bitmap)) })
}

/// Crops a top-first bitmap with a rectangle measured from its bottom-left.
///
/// # Safety
/// `pixels` is valid for `length` bytes and `output` for a write.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn oriel_car_crop(
    pixels: *const u8,
    length: usize,
    width: u32,
    height: u32,
    channels: u32,
    rect: BottomOriginRect,
    output: *mut CRaster,
) -> u32 {
    let Some(format) = Format::from_channels(channels) else { return bitmap::Error::InvalidArgument.into() };
    let pixels = unsafe { bytes(pixels, length) };
    let result = bitmap::crop(pixels, width, height, format, rect);
    status(result, |crop| unsafe { output.write(CRaster::new(0, crop)) })
}
