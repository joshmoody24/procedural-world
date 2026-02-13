use godot::classes::ArrayMesh;
use godot::prelude::*;
use rand::rngs::StdRng;
use rand::SeedableRng;
use std::collections::hash_map::DefaultHasher;
use std::hash::{Hash, Hasher};

pub struct TerraformContext {
    pub seed: u64,
    pub perimeter: Vec<Vector2>,
}

impl TerraformContext {
    pub fn child(&self, index: u64, perimeter: Vec<Vector2>) -> TerraformContext {
        TerraformContext {
            seed: derive_seed(self.seed, index),
            perimeter,
        }
    }

    pub fn rng(&self) -> StdRng {
        StdRng::seed_from_u64(self.seed)
    }
}

pub struct TerraformResult {
    pub meshes: Vec<Gd<ArrayMesh>>,
    pub objects: Vec<PlacedObject>,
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

pub mod flat_terraformer;
