use godot::classes::image::Format;
use godot::classes::Image;
use godot::prelude::*;

use super::utils::poisson_disk::point_in_polygon;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum TerrainMaterial {
    Grass = 0,
    Dirt = 1,
}

pub struct SplatMap {
    pub image: Gd<Image>,
    pub world_origin: Vector2,
    pub world_size: Vector2,
}

/// Per-pixel material weights. Each channel is 0.0-1.0.
/// Index by TerrainMaterial as usize.
pub type MaterialWeights = [f32; 4];

pub struct SplatMapBuilder {
    image: Gd<Image>,
    world_origin: Vector2,
    world_size: Vector2,
    resolution: i32,
}

impl SplatMapBuilder {
    pub fn new(world_origin: Vector2, world_size: Vector2, resolution: i32) -> Self {
        let image = Image::create(resolution, resolution, false, Format::RGBA8).unwrap();
        Self {
            image,
            world_origin,
            world_size,
            resolution,
        }
    }

    pub fn fill(&mut self, material: TerrainMaterial) {
        let w = weights_for(material);
        let color = Color::from_rgba(w[0], w[1], w[2], w[3]);
        self.image.fill(color);
    }

    pub fn paint_world(&mut self, world_pos: Vector2, weights: MaterialWeights) {
        let local = world_pos - self.world_origin;
        let px = ((local.x / self.world_size.x) * self.resolution as f32) as i32;
        let py = ((local.y / self.world_size.y) * self.resolution as f32) as i32;

        if px >= 0 && px < self.resolution && py >= 0 && py < self.resolution {
            let color = Color::from_rgba(weights[0], weights[1], weights[2], weights[3]);
            self.image.set_pixel(px, py, color);
        }
    }

    pub fn blur(&mut self, passes: i32) {
        let res = self.resolution as usize;
        let pixel_count = res * res;

        // Bulk-read image data (one FFI call instead of res² get_pixel calls)
        let raw = self.image.get_data();
        let mut buf: Vec<[f32; 4]> = Vec::with_capacity(pixel_count);
        for i in 0..pixel_count {
            let base = i * 4;
            buf.push([
                raw[base] as f32 / 255.0,
                raw[base + 1] as f32 / 255.0,
                raw[base + 2] as f32 / 255.0,
                raw[base + 3] as f32 / 255.0,
            ]);
        }

        let mut out = vec![[0.0_f32; 4]; pixel_count];

        for _ in 0..passes {
            for y in 0..res {
                for x in 0..res {
                    let mut sum = [0.0_f32; 4];
                    let mut count = 0.0_f32;

                    let y0 = y.saturating_sub(1);
                    let y1 = (y + 1).min(res - 1);
                    let x0 = x.saturating_sub(1);
                    let x1 = (x + 1).min(res - 1);

                    for ny in y0..=y1 {
                        for nx in x0..=x1 {
                            let p = buf[ny * res + nx];
                            sum[0] += p[0];
                            sum[1] += p[1];
                            sum[2] += p[2];
                            sum[3] += p[3];
                            count += 1.0;
                        }
                    }

                    let inv = 1.0 / count;
                    out[y * res + x] = [
                        sum[0] * inv,
                        sum[1] * inv,
                        sum[2] * inv,
                        sum[3] * inv,
                    ];
                }
            }
            std::mem::swap(&mut buf, &mut out);
        }

        // Bulk-write back (one FFI call instead of res² set_pixel calls)
        let mut bytes = PackedByteArray::new();
        bytes.resize(pixel_count * 4);
        for (i, pixel) in buf.iter().enumerate() {
            let base = i * 4;
            bytes[base] = (pixel[0] * 255.0 + 0.5) as u8;
            bytes[base + 1] = (pixel[1] * 255.0 + 0.5) as u8;
            bytes[base + 2] = (pixel[2] * 255.0 + 0.5) as u8;
            bytes[base + 3] = (pixel[3] * 255.0 + 0.5) as u8;
        }
        self.image = Image::create_from_data(
            self.resolution,
            self.resolution,
            false,
            Format::RGBA8,
            &bytes,
        )
        .unwrap();
    }

    pub fn build(self) -> SplatMap {
        SplatMap {
            image: self.image,
            world_origin: self.world_origin,
            world_size: self.world_size,
        }
    }
}

pub fn weights_for(material: TerrainMaterial) -> MaterialWeights {
    std::array::from_fn(|i| if i == material as usize { 1.0 } else { 0.0 })
}

pub fn lerp_weights(a: &MaterialWeights, b: &MaterialWeights, t: f32) -> MaterialWeights {
    std::array::from_fn(|i| a[i] * (1.0 - t) + b[i] * t)
}

pub struct SplatGrid {
    perimeter: Vec<Vector2>,
    origin: Vector2,
    size: Vector2,
    resolution: i32,
}

impl SplatGrid {
    pub fn from_perimeter(perimeter: &[Vector2], resolution: i32) -> Self {
        let min_x = perimeter.iter().map(|p| p.x).fold(f32::INFINITY, f32::min);
        let max_x = perimeter
            .iter()
            .map(|p| p.x)
            .fold(f32::NEG_INFINITY, f32::max);
        let min_y = perimeter.iter().map(|p| p.y).fold(f32::INFINITY, f32::min);
        let max_y = perimeter
            .iter()
            .map(|p| p.y)
            .fold(f32::NEG_INFINITY, f32::max);
        Self {
            perimeter: perimeter.to_vec(),
            origin: Vector2::new(min_x, min_y),
            size: Vector2::new(max_x - min_x, max_y - min_y),
            resolution,
        }
    }

    pub fn paint(&self, f: impl Fn(Vector2) -> Option<MaterialWeights>) -> Vec<super::SplatPaint> {
        let mut paints = Vec::new();
        for py in 0..self.resolution {
            for px in 0..self.resolution {
                let world_pos = Vector2::new(
                    self.origin.x + (px as f32 + 0.5) / self.resolution as f32 * self.size.x,
                    self.origin.y + (py as f32 + 0.5) / self.resolution as f32 * self.size.y,
                );
                if !point_in_polygon(world_pos, &self.perimeter) {
                    continue;
                }
                let uv = Vector2::new(
                    (px as f32 + 0.5) / self.resolution as f32 * 2.0 - 1.0,
                    (py as f32 + 0.5) / self.resolution as f32 * 2.0 - 1.0,
                );
                if let Some(weights) = f(uv) {
                    paints.push(super::SplatPaint { world_pos, weights });
                }
            }
        }
        paints
    }
}
