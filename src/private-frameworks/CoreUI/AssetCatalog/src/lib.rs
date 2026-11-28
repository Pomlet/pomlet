//! Checked reader for compiled asset catalogs (`.car` files): named colors,
//! 1x/2x rasters and their dmp2 bitmap streams.
//!
//! Written from the Oriel CoreUI specs in docs/, the public xcbuild format
//! headers and statistics of observed catalogs. Every structure is bounds-
//! and consistency-checked before use; anything unexpected is an error.

#![no_std]

extern crate alloc;

mod bitmap;
mod bom;
mod catalog;
mod ffi;
mod runtime;

/// Catalog failures; the values match `car::CatalogError`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum Error {
    InvalidArgument = 1,
    NotCatalog,
    NotFound,
    Malformed,
    Unsupported,
    AmbiguousVariant,
    LimitExceeded,
    DecodeFailed,
}
