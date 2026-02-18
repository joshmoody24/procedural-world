use godot::classes::mesh::PrimitiveType;
use godot::classes::{ArrayMesh, SurfaceTool};
use godot::prelude::*;
use rand::rngs::StdRng;
use spade::{ConstrainedDelaunayTriangulation, Point2, Triangulation};

use super::poisson_disk::{point_in_polygon, poisson_disk_sample};

/// Build a triangulated terrain mesh from a polygon boundary.
///
/// Subdivides the perimeter, fills the interior with Poisson disk samples,
/// runs constrained Delaunay triangulation, and builds the mesh using the
/// provided height function for each vertex.
pub fn build_terrain_mesh(
    perimeter: &[Vector2],
    spacing: f32,
    rng: &mut StdRng,
    height_fn: impl Fn(f32, f32) -> f32,
) -> Gd<ArrayMesh> {
    // Subdivide perimeter edges so boundary follows the height function
    let subdivided = subdivide_perimeter(perimeter, spacing);

    // Build constrained Delaunay triangulation
    let mut cdt = ConstrainedDelaunayTriangulation::<Point2<f64>>::new();

    let perim_points: Vec<Point2<f64>> = subdivided
        .iter()
        .map(|p| Point2::new(p.x as f64, p.y as f64))
        .collect();
    cdt.add_constraint_edges(perim_points, true)
        .expect("Failed to add perimeter constraints");

    // Fill interior with Poisson disk samples
    let interior_points = poisson_disk_sample(perimeter, spacing, rng);
    for p in &interior_points {
        let _ = cdt.insert(Point2::new(p.x as f64, p.y as f64));
    }

    // Build mesh from triangles inside the polygon
    let mut st = SurfaceTool::new_gd();
    st.begin(PrimitiveType::TRIANGLES);
    st.set_color(Color::WHITE);

    for face in cdt.inner_faces() {
        let [v0, v1, v2] = face.vertices().map(|v| v.position());

        let cx = ((v0.x + v1.x + v2.x) / 3.0) as f32;
        let cy = ((v0.y + v1.y + v2.y) / 3.0) as f32;
        if !point_in_polygon(Vector2::new(cx, cy), perimeter) {
            continue;
        }

        for v in [v0, v1, v2] {
            let x = v.x as f32;
            let z = v.y as f32; // 2D y -> 3D z
            let y = height_fn(x, z);

            st.set_uv(Vector2::new(x, z));
            st.add_vertex(Vector3::new(x, y, z));
        }
    }

    st.generate_normals();
    st.commit().unwrap()
}

/// Subdivide each edge of a polygon so no segment is longer than `max_spacing`.
pub fn subdivide_perimeter(perimeter: &[Vector2], max_spacing: f32) -> Vec<Vector2> {
    let mut result = Vec::new();
    for i in 0..perimeter.len() {
        let a = perimeter[i];
        let b = perimeter[(i + 1) % perimeter.len()];
        let edge_len = a.distance_to(b);
        let segments = (edge_len / max_spacing).ceil().max(1.0) as usize;
        for s in 0..segments {
            let t = s as f32 / segments as f32;
            result.push(a.lerp(b, t));
        }
    }
    result
}
