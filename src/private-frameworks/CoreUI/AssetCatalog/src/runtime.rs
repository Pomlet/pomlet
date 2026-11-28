//! The C allocator and an aborting panic handler for the freestanding
//! library.

use core::alloc::{GlobalAlloc, Layout};
use core::ffi::c_void;
use core::ptr;

unsafe extern "C" {
    fn malloc(size: usize) -> *mut c_void;
    fn realloc(pointer: *mut c_void, size: usize) -> *mut c_void;
    fn free(pointer: *mut c_void);
    fn posix_memalign(pointer: *mut *mut c_void, alignment: usize, size: usize) -> i32;
    fn abort() -> !;
}

/// malloc's guaranteed alignment on the supported 64-bit targets.
const MALLOC_ALIGNMENT: usize = 16;

struct Malloc;

#[global_allocator]
static ALLOCATOR: Malloc = Malloc;

// SAFETY: the C allocator returns blocks that are valid until freed and
// aligned as requested; over-aligned layouts go through posix_memalign.
unsafe impl GlobalAlloc for Malloc {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        if layout.align() <= MALLOC_ALIGNMENT {
            return unsafe { malloc(layout.size()) }.cast();
        }
        let mut block = ptr::null_mut();
        match unsafe { posix_memalign(&mut block, layout.align(), layout.size()) } {
            0 => block.cast(),
            _ => ptr::null_mut(),
        }
    }

    unsafe fn dealloc(&self, block: *mut u8, _: Layout) {
        unsafe { free(block.cast()) }
    }

    unsafe fn realloc(&self, block: *mut u8, layout: Layout, size: usize) -> *mut u8 {
        if layout.align() <= MALLOC_ALIGNMENT {
            return unsafe { realloc(block.cast(), size) }.cast();
        }
        let moved = unsafe { self.alloc(Layout::from_size_align_unchecked(size, layout.align())) };
        if !moved.is_null() {
            unsafe { ptr::copy_nonoverlapping(block, moved, layout.size().min(size)) };
            unsafe { self.dealloc(block, layout) };
        }
        moved
    }
}

#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! {
    unsafe { abort() }
}

/// The prebuilt `alloc` references the unwinding personality even though
/// this library aborts on panic, so no frame ever reaches it.
#[unsafe(no_mangle)]
extern "C" fn rust_eh_personality() {}
