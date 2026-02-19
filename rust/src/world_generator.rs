use godot::builtin::PackedVector2Array;
use godot::classes::{
    CollisionShape3D, ImageTexture, MeshInstance3D, Node, ShaderMaterial, StaticBody3D,
};
use godot::prelude::*;

use crate::terraformers::forest_terraformer::ForestTerraformer;
use crate::terraformers::lake_terraformer::LakeTerraformer;
use crate::terraformers::splat_map::{SplatMap, SplatMapBuilder, TerrainMaterial};
use crate::terraformers::voronoi_terraformer::{VoronoiCellConfig, VoronoiTerraformer};
use crate::terraformers::{
    MeshMaterial, TerraformContext, TerraformMesh, TerraformResult, Terraformer,
};
use crate::texture_library::TextureLibrary;
use crate::world_config::WorldConfig;

struct GenerationConfig {
    seed: u64,
    world_size: f32,
    splat_resolution: i32,
    height_amplitude: f32,
    noise_frequency: f32,
    path_width: f32,
}

#[derive(GodotClass)]
#[class(base=Node)]
struct WorldGenerator {
    #[export]
    config: Option<Gd<WorldConfig>>,
    #[export]
    texture_library: Option<Gd<TextureLibrary>>,
    #[export]
    terrain_material: Option<Gd<ShaderMaterial>>,

    path_edges: PackedVector2Array,
    base: Base<Node>,
}

#[godot_api]
impl INode for WorldGenerator {
    fn init(base: Base<Node>) -> Self {
        Self {
            config: None,
            texture_library: None,
            terrain_material: None,
            path_edges: PackedVector2Array::new(),
            base,
        }
    }

    fn ready(&mut self) {
        let gen = self.read_config();
        self.setup_texture_library();
        let result = self.run_terraformers(&gen);
        self.store_path_edges(&result);
        let splat_map = self.build_splat_map(&gen, &result);
        let splat_texture = ImageTexture::create_from_image(&splat_map.image)
            .expect("Failed to create splat texture");
        self.instantiate_meshes(result.meshes, &splat_map, &splat_texture);
    }
}

#[godot_api]
impl WorldGenerator {
    #[func]
    fn get_path_edges(&self) -> PackedVector2Array {
        self.path_edges.clone()
    }

    #[func]
    fn get_path_edge_count(&self) -> i32 {
        (self.path_edges.len() / 2) as i32
    }
}

impl WorldGenerator {
    fn read_config(&self) -> GenerationConfig {
        let config = self
            .config
            .as_ref()
            .expect("WorldGenerator requires a WorldConfig");
        let config = config.bind();
        GenerationConfig {
            seed: config.seed as u64,
            world_size: config.world_size_meters,
            splat_resolution: config.splat_map_resolution,
            height_amplitude: config.terrain_height_amplitude,
            noise_frequency: config.terrain_noise_frequency,
            path_width: config.path_width_meters,
        }
    }

    fn setup_texture_library(&mut self) {
        if let (Some(tex_lib), Some(mat)) = (&self.texture_library, &mut self.terrain_material) {
            let tex_array = tex_lib.bind().build_texture_array();
            mat.set_shader_parameter("terrain_textures", &tex_array.to_variant());
        }
    }

    fn run_terraformers(&self, gen: &GenerationConfig) -> TerraformResult {
        let half = gen.world_size / 2.0;
        let perimeter = vec![
            Vector2::new(-half, -half),
            Vector2::new(half, -half),
            Vector2::new(half, half),
            Vector2::new(-half, half),
        ];

        let mut context = TerraformContext {
            seed: gen.seed,
            root_seed: gen.seed,
            perimeter,
            splat_map_resolution: gen.splat_resolution,
            terrain_height_amplitude: gen.height_amplitude,
            terrain_noise_frequency: gen.noise_frequency,
            vertex_spacing_meters: 16.0,
            path_width_meters: gen.path_width,
        };

        let terraformer = VoronoiTerraformer {
            cell_configs: vec![
                VoronoiCellConfig {
                    terraformer: Box::new(LakeTerraformer { depth: 160.0 }),
                    min_radius: 1500.0,
                    min_count: 1,
                    max_count: 1,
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
        terraformer.terraform(&mut context)
    }

    fn store_path_edges(&mut self, result: &TerraformResult) {
        let mut packed_edges = PackedVector2Array::new();
        for &[from, to] in &result.path_edges {
            packed_edges.push(from);
            packed_edges.push(to);
        }
        self.path_edges = packed_edges;
    }

    fn build_splat_map(&self, gen: &GenerationConfig, result: &TerraformResult) -> SplatMap {
        let half = gen.world_size / 2.0;
        let splat_origin = Vector2::new(-half, -half);
        let splat_size = Vector2::new(gen.world_size, gen.world_size);
        let mut splat_builder =
            SplatMapBuilder::new(splat_origin, splat_size, gen.splat_resolution);
        splat_builder.fill(TerrainMaterial::Grass);
        for paint in &result.splat_paints {
            splat_builder.paint_world(paint.world_pos, paint.weights);
        }
        splat_builder.blur(2);
        splat_builder.build()
    }

    fn instantiate_meshes(
        &mut self,
        meshes: Vec<TerraformMesh>,
        splat_map: &SplatMap,
        splat_texture: &Gd<ImageTexture>,
    ) {
        for tm in meshes {
            let mut mesh_instance = MeshInstance3D::new_alloc();
            mesh_instance.set_mesh(&tm.mesh);

            match tm.material {
                MeshMaterial::Terrain => {
                    if let Some(base_mat) = &self.terrain_material {
                        let mut mat: Gd<ShaderMaterial> = base_mat.duplicate().unwrap().cast();
                        mat.set_shader_parameter("splat_map", &splat_texture.to_variant());
                        mat.set_shader_parameter(
                            "splat_origin",
                            &splat_map.world_origin.to_variant(),
                        );
                        mat.set_shader_parameter("splat_size", &splat_map.world_size.to_variant());
                        mesh_instance.set_material_override(&mat);
                    }
                }
                MeshMaterial::Custom(mut mat) => {
                    // Provide terrain textures to custom shaders that need them
                    // (e.g. lakebed reuses the texture array for dirt + caustics).
                    // Shaders that don't declare these uniforms simply ignore them.
                    if let Some(tex_lib) = &self.texture_library {
                        let tex_array = tex_lib.bind().build_texture_array();
                        mat.set_shader_parameter("terrain_textures", &tex_array.to_variant());
                    }
                    mat.set_shader_parameter("splat_map", &splat_texture.to_variant());
                    mat.set_shader_parameter("splat_origin", &splat_map.world_origin.to_variant());
                    mat.set_shader_parameter("splat_size", &splat_map.world_size.to_variant());
                    mesh_instance.set_material_override(&mat);
                }
            }

            if tm.has_collision {
                let shape = tm.mesh.create_trimesh_shape().unwrap();
                let mut collision_shape = CollisionShape3D::new_alloc();
                collision_shape.set_shape(&shape);

                let mut static_body = StaticBody3D::new_alloc();
                static_body.add_child(&collision_shape);

                mesh_instance.add_child(&static_body);
            }

            self.base_mut().add_child(&mesh_instance);
        }
    }
}
