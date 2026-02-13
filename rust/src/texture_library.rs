use godot::classes::image::Format;
use godot::classes::{Image, Resource, Texture2D, Texture2DArray};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=Resource)]
pub struct TextureLibrary {
    #[export]
    pub texture_grass_fine: Option<Gd<Texture2D>>,
    #[export]
    pub texture_grass_coarse: Option<Gd<Texture2D>>,
    #[export]
    pub texture_dirt: Option<Gd<Texture2D>>,
    #[export]
    pub texture_size: i32,

    base: Base<Resource>,
}

#[godot_api]
impl IResource for TextureLibrary {
    fn init(base: Base<Resource>) -> Self {
        Self {
            texture_grass_fine: None,
            texture_grass_coarse: None,
            texture_dirt: None,
            texture_size: 64,
            base,
        }
    }
}

#[godot_api]
impl TextureLibrary {
    #[func]
    pub fn build_texture_array(&self) -> Gd<Texture2DArray> {
        let size = self.texture_size;

        let textures: [Option<&Gd<Texture2D>>; 4] = [
            self.texture_grass_fine.as_ref(),
            self.texture_grass_coarse.as_ref(),
            self.texture_dirt.as_ref(),
            None,
        ];

        let mut images = Array::<Gd<Image>>::new();
        for tex_opt in &textures {
            let img = match tex_opt {
                Some(tex) => {
                    let mut img = tex.get_image().unwrap();
                    if img.get_width() != size || img.get_height() != size {
                        godot_warn!(
                            "TextureLibrary: texture is {}x{}, expected {}x{}. Resizing.",
                            img.get_width(),
                            img.get_height(),
                            size,
                            size,
                        );
                        img.resize(size, size);
                    }
                    if img.get_format() != Format::RGBA8 {
                        img.convert(Format::RGBA8);
                    }
                    img
                }
                None => {
                    let mut img = Image::create(size, size, false, Format::RGBA8).unwrap();
                    img.fill(Color::from_rgba(1.0, 0.0, 1.0, 1.0));
                    img
                }
            };
            images.push(&img);
        }

        let mut tex_array = Texture2DArray::new_gd();
        tex_array.create_from_images(&images);
        tex_array
    }
}
