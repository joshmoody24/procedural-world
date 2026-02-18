use godot::classes::fast_noise_lite::{FractalType, NoiseType};
use godot::classes::FastNoiseLite;
use godot::prelude::*;

/// Create a configured noise generator for terrain height.
pub fn make_noise(seed: i32, frequency: f32) -> Gd<FastNoiseLite> {
    let mut noise = FastNoiseLite::new_gd();
    noise.set_seed(seed);
    noise.set_noise_type(NoiseType::PERLIN);
    noise.set_fractal_type(FractalType::FBM);
    noise.set_frequency(frequency);
    noise.set_fractal_octaves(4);
    noise
}

/// Deterministic terrain height at world coordinates (x, z).
pub fn terrain_height(noise: &Gd<FastNoiseLite>, x: f32, z: f32, amplitude: f32) -> f32 {
    noise.get_noise_2d(x, z) * amplitude
}
