use godot::prelude::*;

struct WildlifePreserve;

#[gdextension]
unsafe impl ExtensionLibrary for WildlifePreserve {}

mod terraformers;
mod world_config;
mod world_generator;
