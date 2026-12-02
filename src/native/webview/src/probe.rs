//! Numeric rendering probes. Pixels are counted, never stored.

use gtk4::prelude::*;
use webkit6::prelude::*;
use webkit6::{SnapshotOptions, SnapshotRegion, WebView};

use crate::diagnostics::{Diag, Diagnostics};

const MAX_PIXELS: i64 = 2_000_000;
const GRID: usize = 32;
const PROBE_WORLD: &str = "pomlet-probe";

pub async fn run(view: &WebView, diagnostics: &Diagnostics) {
    if !diagnostics.render_budget_left() {
        return;
    }

    match white_samples(view).await {
        Ok(white) => diagnostics.record(Diag::WhiteSamples, white as i64, (GRID * GRID) as i64),
        Err(reason) => diagnostics.record(Diag::SnapshotFailure, 0, reason as i64),
    }

    let script = include_str!("probe.js");
    let Ok(result) = view.evaluate_javascript_future(script, Some(PROBE_WORLD), None).await else { return };
    let Some(values) = result.to_json(0).and_then(|json| serde_json::from_str::<Vec<i64>>(&json).ok()) else {
        return;
    };
    if let Some(&flags) = values.first() {
        diagnostics.record(Diag::PageFlags, flags, 0);
    }
    if let [_, x, y] = values[..] {
        diagnostics.record(Diag::EmailCenter, x, y);
    }
}

#[derive(Clone, Copy)]
enum SnapshotFailure {
    Failed = 0,
    Oversized = 1,
}

async fn white_samples(view: &WebView) -> Result<usize, SnapshotFailure> {
    if i64::from(view.width()) * i64::from(view.height()) > MAX_PIXELS {
        return Err(SnapshotFailure::Oversized);
    }
    let texture = view
        .snapshot_future(SnapshotRegion::Visible, SnapshotOptions::NONE)
        .await
        .map_err(|_| SnapshotFailure::Failed)?;
    let (width, height) = (texture.width() as usize, texture.height() as usize);
    if width == 0 || height == 0 {
        return Err(SnapshotFailure::Failed);
    }
    if (width * height) as i64 > MAX_PIXELS {
        return Err(SnapshotFailure::Oversized);
    }

    let stride = width * 4;
    let mut pixels = vec![0; stride * height];
    texture.download(&mut pixels, stride);
    Ok(count_white(&pixels, width, height))
}

/// Counts near-white pixels on a centered GRID×GRID sample lattice.
fn count_white(pixels: &[u8], width: usize, height: usize) -> usize {
    let sample = |index: usize, extent: usize| (2 * index + 1) * extent / (2 * GRID);
    (0..GRID * GRID)
        .filter(|cell| {
            let (x, y) = (sample(cell % GRID, width), sample(cell / GRID, height));
            let offset = (y * width + x) * 4;
            pixels[offset..offset + 4].iter().all(|&channel| channel >= 0xf0)
        })
        .count()
}

#[cfg(test)]
mod tests {
    use super::count_white;

    #[test]
    fn counts_white_samples() {
        let (width, height) = (64, 64);
        let mut pixels = vec![0xff; width * height * 4];
        assert_eq!(count_white(&pixels, width, height), 1024);
        // Darken the top half.
        pixels[..width * height * 2].fill(0);
        assert_eq!(count_white(&pixels, width, height), 512);
    }
}
