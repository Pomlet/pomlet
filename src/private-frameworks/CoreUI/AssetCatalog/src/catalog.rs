//! Named colors and 1x/2x rasters of a checked CAR archive.
//! Written from docs/coreui-checked-catalog.md,
//! docs/coreui-catalog-families.md, the xcbuild `car_format.h` layout and
//! observed catalogs.

use alloc::vec;
use alloc::vec::Vec;

use zerocopy::little_endian::{F64, U16, U32};
use zerocopy::{FromBytes, Immutable, IntoBytes, KnownLayout, Unaligned};

use crate::Error;
use crate::bitmap::{self, Bitmap, BottomOriginRect, Format, Methods};
use crate::bom::{Entry, Store, read};

const ARCHIVE_LIMIT: usize = 64 << 20;
const CACHE_BYTES: usize = 16 << 20;
const CACHE_ENTRIES: usize = 64;

const APPEARANCE: u16 = 7;
const SCALE: u16 = 12;
const IDENTIFIER: u16 = 17;

const LAYOUT_LINK: u16 = 1003;
const LAYOUT_ATLAS: u16 = 1004;
const LAYOUT_COLOR: u16 = 1009;
const TAG_REFERENCE: u32 = 1010;

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct CarHeader {
    magic: [u8; 4],
    ui_version: U32,
    storage_version: U32,
    timestamp: U32,
    renditions: U32,
    creator: [u8; 128],
    other_creator: [u8; 256],
    uuid: [u8; 16],
    checksum: U32,
    schema_version: U32,
    color_space: U32,
    key_semantics: U32,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct KeyFormat {
    magic: [u8; 4],
    reserved: U32,
    count: U32,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Facet {
    hot_spot: [U16; 2],
    count: U16,
}

#[derive(FromBytes, IntoBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Pair {
    attribute: U16,
    value: U16,
}

/// The CSI rendition header.
#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Csi {
    magic: [u8; 4],
    version: U32,
    flags: U32,
    width: U32,
    height: U32,
    scale: U32,
    pixel_format: U32,
    color_space: U32,
    modified: U32,
    layout: U16,
    reserved: U16,
    name: [u8; 128],
    info_length: U32,
    bitmap_count: U32,
    reserved2: U32,
    payload_length: U32,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Tlv {
    tag: U32,
    length: U32,
}

/// An internal link: a crop of another rendition named by compact pairs.
#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Reference {
    magic: [u8; 4],
    padding: U32,
    x: U32,
    y: U32,
    width: U32,
    height: U32,
    layout: U16,
    key_length: U16,
    reserved: U16,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Celm {
    magic: [u8; 4],
    flags: U32,
    compression: U32,
    length: U32,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Rloc {
    magic: [u8; 4],
    version: U32,
    color_space: U32,
    count: U32,
}

const fn four_cc(code: &[u8; 4]) -> u32 {
    u32::from_be_bytes(*code)
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Appearance {
    Default,
    DarkAqua,
}

pub struct Raster {
    pub scale_hundredths: u32,
    pub bitmap: Bitmap,
}

pub struct Catalog {
    archive: Archive,
    cache: Cache,
}

/// The validated, immutable part of a catalog.
struct Archive {
    bytes: Vec<u8>,
    attributes: Vec<u16>,
    facets: Vec<Entry>,
    renditions: Vec<Entry>,
    /// Rendition indices ordered by their identifier attribute.
    by_identifier: Vec<(u16, usize)>,
    system_appearance: Option<u16>,
    dark_appearance: Option<u16>,
}

/// Decoded atlases, dropped all at once when the budget runs out.
#[derive(Default)]
struct Cache {
    atlases: Vec<(usize, Bitmap)>,
    bytes: usize,
}

impl Catalog {
    pub fn open(archive: &[u8]) -> Result<Catalog, Error> {
        if archive.len() > ARCHIVE_LIMIT {
            return Err(Error::LimitExceeded);
        }
        let mut bytes = Vec::new();
        bytes.try_reserve_exact(archive.len()).map_err(|_| Error::LimitExceeded)?;
        bytes.extend_from_slice(archive);
        Ok(Catalog { archive: Archive::parse(bytes)?, cache: Cache::default() })
    }

    pub fn color(&self, name: &[u8], appearance: Appearance) -> Result<[f64; 4], Error> {
        let family = self.archive.family(name, Some(appearance))?;
        match family[..] {
            [index] => self.archive.color(index),
            // Several scales of an image are not a color.
            _ if !family.iter().all(|&index| self.archive.is_color(index)) => Err(Error::Unsupported),
            _ => Err(Error::AmbiguousVariant),
        }
    }

    pub fn representation(&mut self, name: &[u8], scale_hundredths: u32) -> Result<Raster, Error> {
        let scale = match scale_hundredths {
            100 => 1,
            200 => 2,
            _ => return Err(Error::InvalidArgument),
        };
        let family = self.archive.family(name, None)?;
        let index = self.archive.with_scale(&family, scale).ok_or(Error::NotFound)?;
        self.raster(index, scale)
    }

    /// Every 1x and 2x raster of the family, or nothing if any one fails.
    pub fn representations(&mut self, name: &[u8]) -> Result<Vec<Raster>, Error> {
        let family = self.archive.family(name, None)?;
        let scales: Vec<(usize, u16)> =
            [1, 2].into_iter().filter_map(|scale| Some((self.archive.with_scale(&family, scale)?, scale))).collect();
        if scales.is_empty() {
            return Err(Error::NotFound);
        }
        scales.into_iter().map(|(index, scale)| self.raster(index, scale)).collect()
    }

    fn raster(&mut self, index: usize, scale: u16) -> Result<Raster, Error> {
        let archive = &self.archive;
        let (csi, info, _) = archive.rendition(index)?;
        let bitmap = match csi.layout.get() {
            LAYOUT_ATLAS => self.cache.atlas(archive, index)?.clone(),
            LAYOUT_LINK => {
                let (reference, target) = archive.reference(info)?;
                if archive.format(csi)? != archive.format(archive.rendition(target)?.0)? {
                    return Err(Error::Malformed);
                }
                let atlas = self.cache.atlas(archive, target)?;
                let rect = BottomOriginRect {
                    x: reference.x.get(),
                    y: reference.y.get(),
                    width: reference.width.get(),
                    height: reference.height.get(),
                };
                let crop = bitmap::crop(&atlas.pixels, atlas.width, atlas.height, atlas.format, rect)
                    .map_err(|_| Error::Malformed)?;
                if crop.width != csi.width.get() || crop.height != csi.height.get() {
                    return Err(Error::Malformed);
                }
                crop
            }
            _ => return Err(Error::Unsupported),
        };
        Ok(Raster { scale_hundredths: u32::from(scale) * 100, bitmap })
    }
}

impl Archive {
    fn parse(bytes: Vec<u8>) -> Result<Archive, Error> {
        let store = Store::parse(&bytes)?;

        let header = store.named(b"CARHEADER")?.ok_or(Error::NotCatalog)?;
        let (header, _) = read::<CarHeader>(header)?;
        if &header.magic != b"RATC" {
            return Err(Error::NotCatalog);
        }
        if header.storage_version.get() != 17 {
            return Err(Error::Unsupported);
        }

        let attributes = key_format(store.named(b"KEYFORMAT")?.ok_or(Error::Malformed)?)?;
        let facets = store.tree(b"FACETKEYS")?.ok_or(Error::Malformed)?;
        let renditions = store.tree(b"RENDITIONS")?.ok_or(Error::Malformed)?;
        if header.renditions.get() as usize != renditions.len() {
            return Err(Error::Malformed);
        }
        let (mut system_appearance, mut dark_appearance) = (None, None);
        if let Some(appearances) = store.tree(b"APPEARANCEKEYS")? {
            let mut seen = Vec::new();
            for entry in appearances {
                let id = U16::read_from_bytes(entry.value.of(&bytes)).map_err(|_| Error::Malformed)?.get();
                if seen.contains(&id) {
                    return Err(Error::Malformed);
                }
                seen.push(id);
                match entry.key.of(&bytes) {
                    b"NSAppearanceNameSystem" => system_appearance = Some(id),
                    b"NSAppearanceNameDarkAqua" => dark_appearance = Some(id),
                    _ => {}
                }
            }
        }
        drop(store);

        let mut archive = Archive {
            bytes,
            attributes,
            facets,
            renditions,
            by_identifier: Vec::new(),
            system_appearance,
            dark_appearance,
        };
        for facet in 0..archive.facets.len() {
            archive.constraints(facet)?;
        }
        let identifier = archive.position(IDENTIFIER).ok_or(Error::Malformed)?;
        for index in 0..archive.renditions.len() {
            let key = archive.key(index)?;
            let (_, info, _) = archive.rendition(index)?;
            tlvs(info).try_for_each(|tlv| tlv.map(drop))?;
            archive.by_identifier.push((key[identifier].get(), index));
        }
        archive.by_identifier.sort_unstable();
        Ok(archive)
    }

    fn position(&self, attribute: u16) -> Option<usize> {
        self.attributes.iter().position(|&other| other == attribute)
    }

    fn key(&self, index: usize) -> Result<&[U16], Error> {
        let key = <[U16]>::ref_from_bytes(self.renditions[index].key.of(&self.bytes)).map_err(|_| Error::Malformed)?;
        match key.len() == self.attributes.len() {
            true => Ok(key),
            false => Err(Error::Malformed),
        }
    }

    /// The rendition header, its TLV block and its payload.
    fn rendition(&self, index: usize) -> Result<(&Csi, &[u8], &[u8]), Error> {
        let (csi, rest) = read::<Csi>(self.renditions[index].value.of(&self.bytes))?;
        let (info, payload) = rest.split_at_checked(csi.info_length.get() as usize).ok_or(Error::Malformed)?;
        Ok((csi, info, payload))
    }

    /// The facet's attribute constraints, which include its identifier.
    fn constraints(&self, facet: usize) -> Result<&[Pair], Error> {
        let (header, rest) = read::<Facet>(self.facets[facet].value.of(&self.bytes))?;
        let pairs = <[Pair]>::ref_from_bytes_with_elems(rest, header.count.get().into()).map_err(|_| Error::Malformed)?;
        for (i, pair) in pairs.iter().enumerate() {
            let repeated = pairs[..i].iter().any(|other| other.attribute == pair.attribute);
            if repeated || self.position(pair.attribute.get()).is_none() {
                return Err(Error::Malformed);
            }
        }
        match pairs.iter().any(|pair| pair.attribute.get() == IDENTIFIER) {
            true => Ok(pairs),
            false => Err(Error::Malformed),
        }
    }

    /// Selects the renditions of one variant family for `name`.
    ///
    /// Facet constraints and, for colors, the appearance filter come first.
    /// The remaining non-scale attributes form families: the all-default one
    /// wins, otherwise there must be exactly one.
    fn family(&self, name: &[u8], appearance: Option<Appearance>) -> Result<Vec<usize>, Error> {
        if name.is_empty() {
            return Err(Error::InvalidArgument);
        }
        let facet = self.facets.binary_search_by(|facet| facet.key.of(&self.bytes).cmp(name)).map_err(|_| Error::NotFound)?;
        let constraints = self.constraints(facet)?;
        let mut fixed: Vec<usize> = constraints.iter().filter_map(|pair| self.position(pair.attribute.get())).collect();
        fixed.extend(self.position(SCALE));

        let identifier = constraints.iter().find(|pair| pair.attribute.get() == IDENTIFIER).map(|pair| pair.value.get());
        let start = self.by_identifier.partition_point(|&(id, _)| Some(id) < identifier);
        let mut candidates = Vec::new();
        for &(id, index) in &self.by_identifier[start..] {
            if Some(id) != identifier {
                break;
            }
            let key = self.key(index)?;
            let matches = constraints.iter().all(|pair| self.position(pair.attribute.get()).is_some_and(|at| key[at] == pair.value));
            if matches {
                candidates.push(index);
            }
        }

        if let (Some(appearance), Some(at)) = (appearance, self.position(APPEARANCE))
            && !fixed.contains(&at)
        {
            let universal = self.system_appearance.unwrap_or(0);
            let wanted = match appearance {
                Appearance::Default => universal,
                Appearance::DarkAqua => self.dark_appearance.unwrap_or(universal),
            };
            let with = |id: u16| -> Result<Vec<usize>, Error> {
                let mut selected = Vec::new();
                for &index in &candidates {
                    if self.key(index)?[at].get() == id {
                        selected.push(index);
                    }
                }
                Ok(selected)
            };
            let dedicated = with(wanted)?;
            candidates = if dedicated.is_empty() { with(universal)? } else { dedicated };
            fixed.push(at);
        }
        if candidates.is_empty() {
            return Err(Error::NotFound);
        }

        let traits = |index: usize| -> Result<Vec<u16>, Error> {
            let key = self.key(index)?;
            Ok(key.iter().enumerate().filter(|(at, _)| !fixed.contains(at)).map(|(_, value)| value.get()).collect())
        };
        let mut defaults = Vec::new();
        let first = traits(candidates[0])?;
        let mut sole = true;
        for &index in &candidates {
            let values = traits(index)?;
            if values.iter().all(|&value| value == 0) {
                defaults.push(index);
            }
            sole &= values == first;
        }
        match (defaults.is_empty(), sole) {
            (false, _) => Ok(defaults),
            (true, true) => Ok(candidates),
            (true, false) => Err(Error::AmbiguousVariant),
        }
    }

    fn with_scale(&self, family: &[usize], scale: u16) -> Option<usize> {
        let at = self.position(SCALE)?;
        family.iter().copied().find(|&index| self.key(index).is_ok_and(|key| key[at].get() == scale))
    }

    fn format(&self, csi: &Csi) -> Result<Format, Error> {
        match csi.pixel_format.get() {
            format if format == four_cc(b"ARGB") => Ok(Format::Bgra8),
            format if format == four_cc(b"GA8 ") => Ok(Format::Ga8),
            _ => Err(Error::Unsupported),
        }
    }

    /// The link's crop rectangle and the rendition it points into.
    fn reference<'a>(&self, info: &'a [u8]) -> Result<(&'a Reference, usize), Error> {
        let mut link = None;
        for tlv in tlvs(info) {
            let (tag, body) = tlv?;
            if tag == TAG_REFERENCE {
                link = Some(body);
            }
        }
        let (reference, compact) = read::<Reference>(link.ok_or(Error::Malformed)?)?;
        if &reference.magic != b"KLNI" || compact.len() != usize::from(reference.key_length.get()) {
            return Err(Error::Malformed);
        }

        let target = self.resolve(compact)?;
        match self.rendition(target)?.0.layout.get() {
            LAYOUT_ATLAS => Ok((reference, target)),
            // Links into links are cycles or chains, neither of which is observed.
            LAYOUT_LINK => Err(Error::Malformed),
            _ => Err(Error::Unsupported),
        }
    }

    /// Finds the rendition named by compact attribute pairs, optionally
    /// terminated by a zero pair; absent attributes are zero.
    fn resolve(&self, compact: &[u8]) -> Result<usize, Error> {
        let pairs = <[Pair]>::ref_from_bytes(compact).map_err(|_| Error::Malformed)?;
        let pairs = match pairs.split_last() {
            Some((last, rest)) if last.attribute.get() == 0 && last.value.get() == 0 => rest,
            _ => pairs,
        };
        let mut key = vec![U16::ZERO; self.attributes.len()];
        let mut seen = vec![false; self.attributes.len()];
        for pair in pairs {
            let at = self.position(pair.attribute.get()).ok_or(Error::Malformed)?;
            if core::mem::replace(&mut seen[at], true) {
                return Err(Error::Malformed);
            }
            key[at] = pair.value;
        }
        let key = key.as_bytes();
        self.renditions.binary_search_by(|entry| entry.key.of(&self.bytes).cmp(key)).map_err(|_| Error::Malformed)
    }

    fn decode_atlas(&self, index: usize) -> Result<Bitmap, Error> {
        let (csi, _, payload) = self.rendition(index)?;
        let format = self.format(csi)?;
        if payload.len() != csi.payload_length.get() as usize {
            return Err(Error::Malformed);
        }
        let (celm, body) = read::<Celm>(payload)?;
        if &celm.magic != b"MLEC" {
            return Err(Error::Malformed);
        }
        // Only these flag values have native byte-for-byte controls.
        if !matches!(celm.flags.get(), 0 | 2) || celm.compression.get() != 11 {
            return Err(Error::Unsupported);
        }
        if celm.length.get() as usize != body.len() {
            return Err(Error::Malformed);
        }
        bitmap::decode(body, csi.width.get(), csi.height.get(), format as u32, Methods::All).map_err(|error| match error {
            bitmap::Error::Unsupported => Error::Unsupported,
            bitmap::Error::LimitExceeded => Error::LimitExceeded,
            bitmap::Error::DecodeFailed => Error::DecodeFailed,
            bitmap::Error::InvalidArgument | bitmap::Error::Truncated | bitmap::Error::Malformed => Error::Malformed,
        })
    }

    fn is_color(&self, index: usize) -> bool {
        self.rendition(index).is_ok_and(|(csi, _, _)| csi.layout.get() == LAYOUT_COLOR)
    }

    fn color(&self, index: usize) -> Result<[f64; 4], Error> {
        let (csi, _, payload) = self.rendition(index)?;
        if &csi.magic != b"ISTC" {
            return Err(Error::Malformed);
        }
        let plain = csi.version.get() == 1 && csi.flags.get() == 0 && csi.pixel_format.get() == 0;
        if !plain || csi.layout.get() != LAYOUT_COLOR {
            return Err(Error::Unsupported);
        }
        if csi.width.get() != 0 || csi.height.get() != 0 || payload.len() != csi.payload_length.get() as usize {
            return Err(Error::Malformed);
        }

        let (rloc, components) = read::<Rloc>(payload)?;
        if &rloc.magic != b"RLOC" {
            return Err(Error::Malformed);
        }
        // Color space 1 is sRGB; the others are not supported yet.
        if rloc.version.get() != 1 || rloc.color_space.get() != 1 {
            return Err(Error::Unsupported);
        }
        let components = <[F64]>::ref_from_bytes(components).map_err(|_| Error::Malformed)?;
        if components.len() != rloc.count.get() as usize {
            return Err(Error::Malformed);
        }
        let [red, green, blue, alpha] = components else { return Err(Error::Unsupported) };
        let rgba = [red.get(), green.get(), blue.get(), alpha.get()];
        match rgba.iter().all(|component| (0.0..=1.0).contains(component)) {
            true => Ok(rgba),
            false => Err(Error::Malformed),
        }
    }
}

fn key_format(block: &[u8]) -> Result<Vec<u16>, Error> {
    let (header, rest) = read::<KeyFormat>(block)?;
    if &header.magic != b"tmfk" {
        return Err(Error::Malformed);
    }
    let identifiers =
        <[U32]>::ref_from_bytes_with_elems(rest, header.count.get() as usize).map_err(|_| Error::Malformed)?;
    let mut attributes = Vec::with_capacity(identifiers.len());
    for identifier in identifiers {
        let attribute = u16::try_from(identifier.get()).map_err(|_| Error::Malformed)?;
        if attribute == 0 || attributes.contains(&attribute) {
            return Err(Error::Malformed);
        }
        attributes.push(attribute);
    }
    Ok(attributes)
}

/// The tag and body of each TLV record.
fn tlvs(mut info: &[u8]) -> impl Iterator<Item = Result<(u32, &[u8]), Error>> {
    core::iter::from_fn(move || {
        if info.is_empty() {
            return None;
        }
        let record = read::<Tlv>(info).and_then(|(tlv, rest)| {
            let (body, rest) = rest.split_at_checked(tlv.length.get() as usize).ok_or(Error::Malformed)?;
            info = rest;
            Ok((tlv.tag.get(), body))
        });
        if record.is_err() {
            info = &[];
        }
        Some(record)
    })
}

impl Cache {
    fn atlas(&mut self, archive: &Archive, index: usize) -> Result<&Bitmap, Error> {
        if let Some(at) = self.atlases.iter().position(|&(other, _)| other == index) {
            return Ok(&self.atlases[at].1);
        }
        let bitmap = archive.decode_atlas(index)?;
        if self.atlases.len() == CACHE_ENTRIES || self.bytes + bitmap.pixels.len() > CACHE_BYTES {
            self.atlases.clear();
            self.bytes = 0;
        }
        self.bytes += bitmap.pixels.len();
        self.atlases.push((index, bitmap));
        Ok(&self.atlases[self.atlases.len() - 1].1)
    }
}
