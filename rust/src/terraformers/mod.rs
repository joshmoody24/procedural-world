use godot::classes::ArrayMesh;
use godot::prelude::*;
use rand::rngs::StdRng;
use rand::SeedableRng;
use std::collections::hash_map::DefaultHasher;
use std::hash::{Hash, Hasher};

pub mod flat_terraformer;
pub mod forest_terraformer;
pub mod lake_terraformer;
pub mod splat_map;
pub mod utils;

use splat_map::MaterialWeights;

pub struct TerraformContext {
    pub seed: u64,
    pub perimeter: Vec<Vector2>,
    pub splat_map_resolution: i32,
    pub terrain_height_amplitude: f32,
    pub terrain_noise_frequency: f32,
}

impl TerraformContext {
    pub fn child(&self, index: u64, perimeter: Vec<Vector2>) -> Self {
        TerraformContext {
            seed: derive_seed(self.seed, index),
            perimeter,
            splat_map_resolution: self.splat_map_resolution,
            terrain_height_amplitude: self.terrain_height_amplitude,
            terrain_noise_frequency: self.terrain_noise_frequency,
        }
    }

    pub fn rng(&self) -> StdRng {
        StdRng::seed_from_u64(self.seed)
    }
}

pub struct SplatPaint {
    pub world_pos: Vector2,
    pub weights: MaterialWeights,
}

pub struct TerraformResult {
    pub meshes: Vec<Gd<ArrayMesh>>,
    pub objects: Vec<PlacedObject>,
    pub splat_paints: Vec<SplatPaint>,
}

pub struct PlacedObject {
    pub scene: Gd<PackedScene>,
    pub transform: Transform3D,
}

pub trait Terraformer {
    fn terraform(&self, context: &mut TerraformContext) -> TerraformResult;
}

fn derive_seed(seed: u64, index: u64) -> u64 {
    let mut hasher = DefaultHasher::new();
    seed.hash(&mut hasher);
    index.hash(&mut hasher);
    hasher.finish()
}
