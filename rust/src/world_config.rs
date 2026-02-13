use godot::classes::Resource;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=Resource)]
pub struct WorldConfig {
    #[export]
    pub seed: u32,
    #[export]
    pub world_size_meters: f32,
    #[export]
    pub splat_map_resolution: i32,

    base: Base<Resource>,
}

#[godot_api]
impl IResource for WorldConfig {
    fn init(base: Base<Resource>) -> Self {
        Self {
            seed: 0,
            world_size_meters: 1000.0,
            splat_map_resolution: 256,
            base,
        }
    }
}
