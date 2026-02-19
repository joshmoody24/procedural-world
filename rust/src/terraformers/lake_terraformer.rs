use godot::classes::{Shader, ShaderMaterial};
use godot::prelude::*;

use super::splat_map::{weights_for, SplatGrid, TerrainMaterial};
use super::utils::clip::clip_mesh;
use super::utils::height::{make_noise, terrain_height};
use super::utils::mesh::{build_flat_fan_mesh, build_terrain_mesh};
use super::{MeshMaterial, TerraformContext, TerraformMesh, TerraformResult, Terraformer};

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
        let height_fn = |x: f32, z: f32| -> f32 {
            let base = terrain_height(&noise, x, z, amplitude);
            let edge_dist = min_distance_to_edge(Vector2::new(x, z), perimeter);
            let t = (edge_dist / max_edge_dist).clamp(0.0, 1.0);
            let depression = t * t * depth;
            base - depression
        };

        let mut rng = context.rng();
        let mesh = build_terrain_mesh(
            perimeter,
            context.vertex_spacing_meters,
            &mut rng,
            height_fn,
        );

        // Water level = minimum terrain height at perimeter vertices
        let water_level = perimeter
            .iter()
            .map(|p| height_fn(p.x, p.y))
            .fold(f32::INFINITY, f32::min);

        // Clip terrain into above-water and below-water halves
        let water_plane_pos = Plane::new(Vector3::UP, water_level);
        let water_plane_neg = Plane::new(Vector3::DOWN, -water_level);
        let above = clip_mesh(&mesh, water_plane_pos);
        let below = clip_mesh(&mesh, water_plane_neg);

        // Flat water surface
        let water_surface = build_flat_fan_mesh(perimeter, water_level);

        // Load materials
        let lakebed_material = load_lakebed_material();
        let water_material = load_water_material();

        let dirt = weights_for(TerrainMaterial::Dirt);
        let grid = SplatGrid::from_perimeter(perimeter, context.splat_map_resolution);
        let splat_paints = grid.paint(|_uv| Some(dirt));

        TerraformResult {
            meshes: vec![
                TerraformMesh::terrain(above),
                TerraformMesh {
                    mesh: below,
                    material: MeshMaterial::Custom(lakebed_material),
                    has_collision: true,
                },
                TerraformMesh {
                    mesh: water_surface,
                    material: MeshMaterial::Custom(water_material),
                    has_collision: false,
                },
            ],
            objects: vec![],
            splat_paints,
            path_edges: vec![],
        }
    }
}

fn load_lakebed_material() -> Gd<ShaderMaterial> {
    let shader = load::<Shader>("res://materials/shaders/lakebed.gdshader");
    let mut mat = ShaderMaterial::new_gd();
    mat.set_shader(&shader);
    mat
}

fn load_water_material() -> Gd<ShaderMaterial> {
    let shader = load::<Shader>("res://materials/shaders/water.gdshader");
    let mut mat = ShaderMaterial::new_gd();
    mat.set_shader(&shader);
    mat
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
