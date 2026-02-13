use godot::classes::SurfaceTool;
use godot::prelude::*;

use super::{TerraformContext, TerraformResult, Terraformer};

pub struct FlatTerraformer;

impl Terraformer for FlatTerraformer {
    fn terraform(&self, context: &mut TerraformContext) -> TerraformResult {
        let perimeter = &context.perimeter;
        let centroid = perimeter.iter().sum::<Vector2>() / perimeter.len() as f32;

        let mut st = SurfaceTool::new_gd();
        st.begin(godot::classes::mesh::PrimitiveType::TRIANGLES);
        st.set_color(Color::from_rgb(0.3, 0.6, 0.2));

        for i in 0..perimeter.len() {
            let a = perimeter[i];
            let b = perimeter[(i + 1) % perimeter.len()];

            st.add_vertex(Vector3::new(centroid.x, 0.0, centroid.y));
            st.add_vertex(Vector3::new(a.x, 0.0, a.y));
            st.add_vertex(Vector3::new(b.x, 0.0, b.y));
        }

        st.generate_normals();
        let mesh = st.commit().unwrap();

        TerraformResult {
            meshes: vec![mesh],
            objects: vec![],
        }
    }
}
