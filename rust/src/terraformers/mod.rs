use godot::classes::{ArrayMesh, ShaderMaterial};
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
pub mod voronoi_terraformer;

use splat_map::MaterialWeights;

pub struct TerraformContext {
    pub seed: u64,
    /// Seed that stays constant across all child contexts, used for global terrain noise.
    pub root_seed: u64,
    pub perimeter: Vec<Vector2>,
    pub splat_map_resolution: i32,
    pub terrain_height_amplitude: f32,
    pub terrain_noise_frequency: f32,
    pub vertex_spacing_meters: f32,
    pub path_width_meters: f32,
}

impl TerraformContext {
    pub fn child(&self, index: u64, perimeter: Vec<Vector2>) -> Self {
        TerraformContext {
            seed: derive_seed(self.seed, index),
            root_seed: self.root_seed,
            perimeter,
            splat_map_resolution: self.splat_map_resolution,
            terrain_height_amplitude: self.terrain_height_amplitude,
            terrain_noise_frequency: self.terrain_noise_frequency,
            vertex_spacing_meters: self.vertex_spacing_meters,
            path_width_meters: self.path_width_meters,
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

pub enum MeshMaterial {
    /// WorldGenerator applies the terrain shader with splat map uniforms.
    Terrain,
    /// Terraformer provides its own material (water, lakebed, etc.).
    Custom(Gd<ShaderMaterial>),
}

pub struct TerraformMesh {
    pub mesh: Gd<ArrayMesh>,
    pub material: MeshMaterial,
    /// Whether to generate a collision shape for this mesh.
    pub has_collision: bool,
}

impl TerraformMesh {
    /// Convenience for a mesh that gets the terrain shader and collision.
    pub fn terrain(mesh: Gd<ArrayMesh>) -> Self {
        Self {
            mesh,
            material: MeshMaterial::Terrain,
            has_collision: true,
        }
    }
}

pub struct TerraformResult {
    pub meshes: Vec<TerraformMesh>,
    pub objects: Vec<PlacedObject>,
    pub splat_paints: Vec<SplatPaint>,
    pub path_edges: Vec<[Vector2; 2]>,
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
