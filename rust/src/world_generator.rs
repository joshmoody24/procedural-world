use godot::classes::{CollisionShape3D, MeshInstance3D, Node, StaticBody3D};
use godot::prelude::*;

use crate::terraformers::flat_terraformer::FlatTerraformer;
use crate::terraformers::{TerraformContext, Terraformer};
use crate::world_config::WorldConfig;

#[derive(GodotClass)]
#[class(base=Node)]
struct WorldGenerator {
    #[export]
    config: Option<Gd<WorldConfig>>,

    base: Base<Node>,
}

#[godot_api]
impl INode for WorldGenerator {
    fn init(base: Base<Node>) -> Self {
        Self { config: None, base }
    }

    fn ready(&mut self) {
        let (seed, world_size) = {
            let config = self
                .config
                .as_ref()
                .expect("WorldGenerator requires a WorldConfig");
            let config = config.bind();
            (config.seed, config.world_size_meters)
        };

        let half = world_size / 2.0;
        let perimeter = vec![
            Vector2::new(-half, -half),
            Vector2::new(half, -half),
            Vector2::new(half, half),
            Vector2::new(-half, half),
        ];

        let mut context = TerraformContext {
            seed: seed as u64,
            perimeter,
        };

        let terraformer = FlatTerraformer;
        let result = terraformer.terraform(&mut context);

        for mesh in result.meshes {
            let mut mesh_instance = MeshInstance3D::new_alloc();
            mesh_instance.set_mesh(&mesh);

            // Trimesh collider for static terrain
            let shape = mesh.create_trimesh_shape().unwrap();
            let mut collision_shape = CollisionShape3D::new_alloc();
            collision_shape.set_shape(&shape);

            let mut static_body = StaticBody3D::new_alloc();
            static_body.add_child(&collision_shape);

            mesh_instance.add_child(&static_body);
            self.base_mut().add_child(&mesh_instance);
        }
    }
}
