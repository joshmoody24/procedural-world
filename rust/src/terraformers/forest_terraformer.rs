use super::splat_map::{weights_for, SplatGrid, TerrainMaterial};
use super::utils::height::{make_noise, terrain_height};
use super::utils::mesh::build_terrain_mesh;
use super::{TerraformContext, TerraformMesh, TerraformResult, Terraformer};

pub struct ForestTerraformer {}

impl Terraformer for ForestTerraformer {
    fn terraform(&self, context: &mut TerraformContext) -> TerraformResult {
        let perimeter = &context.perimeter;
        let noise = make_noise(context.root_seed as i32, context.terrain_noise_frequency);
        let amplitude = context.terrain_height_amplitude;

        let mut rng = context.rng();
        let mesh = build_terrain_mesh(
            perimeter,
            context.vertex_spacing_meters,
            &mut rng,
            |x, z| terrain_height(&noise, x, z, amplitude),
        );

        let grass = weights_for(TerrainMaterial::Grass);
        let grid = SplatGrid::from_perimeter(perimeter, context.splat_map_resolution);
        let splat_paints = grid.paint(|_uv| Some(grass));

        TerraformResult {
            meshes: vec![TerraformMesh::terrain(mesh)],
            objects: vec![],
            splat_paints,
            path_edges: vec![],
        }
    }
}
