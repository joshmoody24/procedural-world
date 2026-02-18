use godot::classes::{
    CollisionShape3D, ImageTexture, MeshInstance3D, Node, ShaderMaterial, StaticBody3D,
};
use godot::prelude::*;

use crate::terraformers::forest_terraformer::ForestTerraformer;
use crate::terraformers::lake_terraformer::LakeTerraformer;
use crate::terraformers::splat_map::{SplatMapBuilder, TerrainMaterial};
use crate::terraformers::voronoi_terraformer::{VoronoiCellConfig, VoronoiTerraformer};
use crate::terraformers::{TerraformContext, Terraformer};
use crate::texture_library::TextureLibrary;
use crate::world_config::WorldConfig;

#[derive(GodotClass)]
#[class(base=Node)]
struct WorldGenerator {
    #[export]
    config: Option<Gd<WorldConfig>>,
    #[export]
    texture_library: Option<Gd<TextureLibrary>>,
    #[export]
    terrain_material: Option<Gd<ShaderMaterial>>,

    base: Base<Node>,
}

#[godot_api]
impl INode for WorldGenerator {
    fn init(base: Base<Node>) -> Self {
        Self {
            config: None,
            texture_library: None,
            terrain_material: None,
            base,
        }
    }

    fn ready(&mut self) {
        let (seed, world_size, splat_res, height_amp, noise_freq) = {
            let config = self
                .config
                .as_ref()
                .expect("WorldGenerator requires a WorldConfig");
            let config = config.bind();
            (
                config.seed,
                config.world_size_meters,
                config.splat_map_resolution,
                config.terrain_height_amplitude,
                config.terrain_noise_frequency,
            )
        };

        if let (Some(tex_lib), Some(mat)) = (&self.texture_library, &mut self.terrain_material) {
            let tex_array = tex_lib.bind().build_texture_array();
            mat.set_shader_parameter("terrain_textures", &tex_array.to_variant());
        }

        let half = world_size / 2.0;
        let perimeter = vec![
            Vector2::new(-half, -half),
            Vector2::new(half, -half),
            Vector2::new(half, half),
            Vector2::new(-half, half),
        ];

        let mut context = TerraformContext {
            seed: seed as u64,
            root_seed: seed as u64,
            perimeter,
            splat_map_resolution: splat_res,
            terrain_height_amplitude: height_amp,
            terrain_noise_frequency: noise_freq,
            vertex_spacing_meters: 16.0,
        };

        let terraformer = VoronoiTerraformer {
            cell_configs: vec![
                VoronoiCellConfig {
                    terraformer: Box::new(LakeTerraformer { depth: 20.0 }),
                    min_radius: 200.0,
                    min_count: 1,
                    max_count: 3,
                    constraints: vec![],
                },
                VoronoiCellConfig {
                    terraformer: Box::new(ForestTerraformer {}),
                    min_radius: 150.0,
                    min_count: 0,
                    max_count: 9999,
                    constraints: vec![],
                },
            ],
        };
        let result = terraformer.terraform(&mut context);

        // build splat map
        let splat_origin = Vector2::new(-half, -half);
        let splat_size = Vector2::new(world_size, world_size);
        let mut splat_builder = SplatMapBuilder::new(splat_origin, splat_size, splat_res);
        splat_builder.fill(TerrainMaterial::Grass);
        for paint in &result.splat_paints {
            splat_builder.paint_world(paint.world_pos, paint.weights);
        }
        let splat_map = splat_builder.build();

        let splat_texture = ImageTexture::create_from_image(&splat_map.image)
            .expect("Failed to create splat texture");

        for mesh in result.meshes {
            let mut mesh_instance = MeshInstance3D::new_alloc();
            mesh_instance.set_mesh(&mesh);

            if let Some(base_mat) = &self.terrain_material {
                let mut mat: Gd<ShaderMaterial> = base_mat.duplicate().unwrap().cast();
                mat.set_shader_parameter("splat_map", &splat_texture.to_variant());
                mat.set_shader_parameter("splat_origin", &splat_map.world_origin.to_variant());
                mat.set_shader_parameter("splat_size", &splat_map.world_size.to_variant());
                mesh_instance.set_material_override(&mat);
            }

            // generate collider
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
