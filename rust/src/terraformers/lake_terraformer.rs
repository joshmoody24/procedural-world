use godot::prelude::*;

use super::splat_map::{weights_for, SplatGrid, TerrainMaterial};
use super::utils::height::{make_noise, terrain_height};
use super::utils::mesh::build_terrain_mesh;
use super::{TerraformContext, TerraformResult, Terraformer};

pub struct LakeTerraformer {
    pub vertex_spacing_meters: f32,
    pub depth: f32,
}

impl Terraformer for LakeTerraformer {
    fn terraform(&self, context: &mut TerraformContext) -> TerraformResult {
        let perimeter = &context.perimeter;
        let noise = make_noise(context.seed as i32, context.terrain_noise_frequency);
        let amplitude = context.terrain_height_amplitude;

        let centroid = perimeter.iter().sum::<Vector2>() / perimeter.len() as f32;
        let max_dist = perimeter
            .iter()
            .map(|p| p.distance_to(centroid))
            .fold(0.0f32, f32::max);

        let depth = self.depth;
        let mut rng = context.rng();
        let mesh = build_terrain_mesh(perimeter, self.vertex_spacing_meters, &mut rng, |x, z| {
            let base = terrain_height(&noise, x, z, amplitude);
            let dist = Vector2::new(x, z).distance_to(centroid);
            let t = 1.0 - (dist / max_dist).clamp(0.0, 1.0);
            // Smooth falloff: t=0 at perimeter (no depression), t=1 at center (full depth)
            let depression = t * t * depth;
            base - depression
        });

        let dirt = weights_for(TerrainMaterial::Dirt);
        let grid = SplatGrid::from_perimeter(perimeter, context.splat_map_resolution);
        let splat_paints = grid.paint(|_uv| Some(dirt));

        TerraformResult {
            meshes: vec![mesh],
            objects: vec![],
            splat_paints,
        }
    }
}
