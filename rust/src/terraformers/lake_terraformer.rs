use godot::prelude::*;

use super::splat_map::{weights_for, SplatGrid, TerrainMaterial};
use super::utils::height::{make_noise, terrain_height};
use super::utils::mesh::build_terrain_mesh;
use super::{TerraformContext, TerraformResult, Terraformer};

pub struct LakeTerraformer {
    pub depth: f32,
}

impl Terraformer for LakeTerraformer {
    fn terraform(&self, context: &mut TerraformContext) -> TerraformResult {
        let perimeter = &context.perimeter;
        let noise = make_noise(context.root_seed as i32, context.terrain_noise_frequency);
        let amplitude = context.terrain_height_amplitude;

        // Use distance-to-nearest-edge so depression is exactly zero at all boundary
        // points, preventing height seams with adjacent cells.
        let centroid = perimeter.iter().sum::<Vector2>() / perimeter.len() as f32;
        let max_edge_dist = min_distance_to_edge(centroid, perimeter);

        let depth = self.depth;
        let mut rng = context.rng();
        let mesh = build_terrain_mesh(
            perimeter,
            context.vertex_spacing_meters,
            &mut rng,
            |x, z| {
                let base = terrain_height(&noise, x, z, amplitude);
                let edge_dist = min_distance_to_edge(Vector2::new(x, z), perimeter);
                let t = (edge_dist / max_edge_dist).clamp(0.0, 1.0);
                let depression = t * t * depth;
                base - depression
            },
        );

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

fn min_distance_to_edge(point: Vector2, perimeter: &[Vector2]) -> f32 {
    let mut min_dist = f32::MAX;
    for i in 0..perimeter.len() {
        let a = perimeter[i];
        let b = perimeter[(i + 1) % perimeter.len()];
        let ab = b - a;
        let t = (point - a).dot(ab) / ab.dot(ab);
        let closest = a + ab * t.clamp(0.0, 1.0);
        min_dist = min_dist.min(point.distance_to(closest));
    }
    min_dist
}
