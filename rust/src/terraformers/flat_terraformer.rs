use godot::classes::SurfaceTool;
use godot::prelude::*;

use super::splat_map::{lerp_weights, weights_for, SplatGrid, TerrainMaterial};
use super::{TerraformContext, TerraformMesh, TerraformResult, Terraformer};

pub struct FlatTerraformer;

impl Terraformer for FlatTerraformer {
    fn terraform(&self, context: &mut TerraformContext) -> TerraformResult {
        let perimeter = &context.perimeter;
        let centroid = perimeter.iter().sum::<Vector2>() / perimeter.len() as f32;

        let mut st = SurfaceTool::new_gd();
        st.begin(godot::classes::mesh::PrimitiveType::TRIANGLES);
        st.set_color(Color::WHITE);

        for i in 0..perimeter.len() {
            let a = perimeter[i];
            let b = perimeter[(i + 1) % perimeter.len()];

            st.set_uv(Vector2::new(centroid.x, centroid.y));
            st.add_vertex(Vector3::new(centroid.x, 0.0, centroid.y));

            st.set_uv(Vector2::new(a.x, a.y));
            st.add_vertex(Vector3::new(a.x, 0.0, a.y));

            st.set_uv(Vector2::new(b.x, b.y));
            st.add_vertex(Vector3::new(b.x, 0.0, b.y));
        }

        st.generate_normals();
        let mesh = st.commit().unwrap();

        // Temp: dirt square in the center with soft blend edge
        let grass = weights_for(TerrainMaterial::Grass);
        let dirt = weights_for(TerrainMaterial::Dirt);
        let grid = SplatGrid::from_perimeter(perimeter, context.splat_map_resolution);
        let splat_paints = grid.paint(|uv| {
            let d = uv.x.abs().max(uv.y.abs());
            if d < 0.5 {
                let t = ((d - 0.25) / 0.25).clamp(0.0, 1.0);
                Some(lerp_weights(&dirt, &grass, t))
            } else {
                None
            }
        });

        TerraformResult {
            meshes: vec![TerraformMesh::terrain(mesh)],
            objects: vec![],
            splat_paints,
            path_edges: vec![],
        }
    }
}
