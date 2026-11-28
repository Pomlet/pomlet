//! Checked BOM store: block table, named variables and B+ trees.
//! Written from the xcbuild `bom_format.h` layout and observed catalogs.

use alloc::vec::Vec;

use zerocopy::big_endian::{U16, U32};
use zerocopy::{FromBytes, Immutable, KnownLayout, Unaligned};

use crate::Error;

const MAX_BLOCKS: usize = 262_144;
const MAX_TREE_ENTRIES: usize = 65_536;

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Header {
    magic: [u8; 8],
    version: U32,
    blocks: U32,
    index_offset: U32,
    index_length: U32,
    variables_offset: U32,
    variables_length: U32,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct Pointer {
    address: U32,
    length: U32,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct VariableHeader {
    block: U32,
    name_length: u8,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct TreeHeader {
    magic: [u8; 4],
    version: U32,
    root: U32,
    node_size: U32,
    entries: U32,
    unknown: u8,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct NodeHeader {
    is_leaf: U16,
    count: U16,
    forward: U32,
    backward: U32,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct NodeEntry {
    value: U32,
    key: U32,
}

/// A checked byte range of the archive.
#[derive(Clone, Copy)]
pub struct Span {
    start: u32,
    length: u32,
}

impl Span {
    pub fn of(self, bytes: &[u8]) -> &[u8] {
        &bytes[self.start as usize..][..self.length as usize]
    }
}

#[derive(Clone, Copy)]
pub struct Entry {
    pub key: Span,
    pub value: Span,
}

pub struct Store<'a> {
    bytes: &'a [u8],
    blocks: &'a [Pointer],
    variables: Vec<(&'a [u8], u32)>,
}

/// Reads a `T` at the start of `bytes`.
pub fn read<T: FromBytes + KnownLayout + Immutable>(bytes: &[u8]) -> Result<(&T, &[u8]), Error> {
    T::ref_from_prefix(bytes).map_err(|_| Error::Malformed)
}

fn region(bytes: &[u8], offset: U32, length: U32) -> Result<&[u8], Error> {
    let range = offset.get() as usize..offset.get() as usize + length.get() as usize;
    bytes.get(range).ok_or(Error::Malformed)
}

impl<'a> Store<'a> {
    pub fn parse(bytes: &'a [u8]) -> Result<Store<'a>, Error> {
        let (header, _) = read::<Header>(bytes).map_err(|_| Error::NotCatalog)?;
        if &header.magic != b"BOMStore" || header.version.get() != 1 {
            return Err(Error::NotCatalog);
        }

        let (count, index) = read::<U32>(region(bytes, header.index_offset, header.index_length)?)?;
        let count = count.get() as usize;
        let (blocks, _) = <[Pointer]>::ref_from_prefix_with_elems(index, count).map_err(|_| Error::Malformed)?;
        if count > MAX_BLOCKS {
            return Err(Error::LimitExceeded);
        }

        let (count, mut rest) = read::<U32>(region(bytes, header.variables_offset, header.variables_length)?)?;
        let mut variables: Vec<(&[u8], u32)> = Vec::new();
        for _ in 0..count.get() {
            let (variable, after) = read::<VariableHeader>(rest)?;
            let (name, after) = after.split_at_checked(variable.name_length.into()).ok_or(Error::Malformed)?;
            if variable.block.get() as usize >= blocks.len() || variables.iter().any(|&(other, _)| other == name) {
                return Err(Error::Malformed);
            }
            variables.push((name, variable.block.get()));
            rest = after;
        }

        Ok(Store { bytes, blocks, variables })
    }

    pub fn variable(&self, name: &[u8]) -> Option<u32> {
        self.variables.iter().find(|&&(other, _)| other == name).map(|&(_, block)| block)
    }

    pub fn span(&self, block: u32) -> Result<Span, Error> {
        let pointer = self.blocks.get(block as usize).ok_or(Error::Malformed)?;
        let (start, length) = (pointer.address.get(), pointer.length.get());
        let end = start.checked_add(length).ok_or(Error::Malformed)?;
        match end as usize <= self.bytes.len() {
            true => Ok(Span { start, length }),
            false => Err(Error::Malformed),
        }
    }

    pub fn block(&self, block: u32) -> Result<&'a [u8], Error> {
        Ok(self.span(block)?.of(self.bytes))
    }

    pub fn named(&self, name: &[u8]) -> Result<Option<&'a [u8]>, Error> {
        self.variable(name).map(|block| self.block(block)).transpose()
    }

    /// The entries of the named tree in key order, or `None` if absent.
    ///
    /// The root is a leaf, or an interior node listing all but the last leaf
    /// of the forward chain. Keys must be strictly ascending.
    pub fn tree(&self, name: &[u8]) -> Result<Option<Vec<Entry>>, Error> {
        let Some(block) = self.named(name)? else { return Ok(None) };
        let (header, _) = read::<TreeHeader>(block)?;
        if &header.magic != b"tree" || header.version.get() != 1 {
            return Err(Error::Malformed);
        }
        let total = header.entries.get() as usize;
        if total > MAX_TREE_ENTRIES {
            return Err(Error::LimitExceeded);
        }

        let root = self.node(header.root.get())?;
        let leaves = match root.leaf {
            true if root.forward == 0 && root.backward == 0 => Vec::from([root]),
            true => return Err(Error::Malformed),
            false => self.leaf_chain(&root)?,
        };

        let mut entries = Vec::with_capacity(total);
        for leaf in &leaves {
            for entry in leaf.entries {
                if entries.len() == total {
                    return Err(Error::Malformed);
                }
                entries.push(Entry { key: self.span(entry.key.get())?, value: self.span(entry.value.get())? });
            }
        }
        let ascending = entries.windows(2).all(|pair| pair[0].key.of(self.bytes) < pair[1].key.of(self.bytes));
        match entries.len() == total && ascending {
            true => Ok(Some(entries)),
            false => Err(Error::Malformed),
        }
    }

    fn leaf_chain(&self, root: &Node<'a>) -> Result<Vec<Node<'a>>, Error> {
        let children: Vec<u32> = root.entries.iter().map(|entry| entry.value.get()).collect();
        let (Some(&first), 0, 0) = (children.first(), root.forward, root.backward) else {
            return Err(Error::Malformed);
        };

        let mut leaves: Vec<Node> = Vec::with_capacity(children.len() + 1);
        let (mut index, mut previous) = (first, 0);
        loop {
            let leaf = self.node(index)?;
            let listed = children.get(leaves.len()).is_none_or(|&child| child == index);
            if !leaf.leaf || leaf.backward != previous || !listed || leaves.len() > children.len() {
                return Err(Error::Malformed);
            }
            let forward = leaf.forward;
            leaves.push(leaf);
            if forward == 0 {
                break;
            }
            (index, previous) = (forward, index);
        }
        match leaves.len() == children.len() + 1 {
            true => Ok(leaves),
            false => Err(Error::Malformed),
        }
    }

    fn node(&self, block: u32) -> Result<Node<'a>, Error> {
        let (header, rest) = read::<NodeHeader>(self.block(block)?)?;
        let leaf = match header.is_leaf.get() {
            0 => false,
            1 => true,
            _ => return Err(Error::Malformed),
        };
        let (entries, _) =
            <[NodeEntry]>::ref_from_prefix_with_elems(rest, header.count.get().into()).map_err(|_| Error::Malformed)?;
        Ok(Node { leaf, forward: header.forward.get(), backward: header.backward.get(), entries })
    }
}

struct Node<'a> {
    leaf: bool,
    forward: u32,
    backward: u32,
    entries: &'a [NodeEntry],
}

