use godot::classes::mesh::PrimitiveType;
use godot::classes::{ArrayMesh, SurfaceTool};
use godot::prelude::*;
use rand::rngs::StdRng;
use spade::{ConstrainedDelaunayTriangulation, Point2, Triangulation};

use super::poisson_disk::{point_in_polygon, poisson_disk_sample};

/// Build a triangulated terrain mesh from a polygon boundary.
///
/// The perimeter should be pre-subdivided to the desired vertex density.
/// Fills the interior with Poisson disk samples, runs constrained Delaunay
/// triangulation, and builds the mesh using the provided height function
/// for each vertex.
pub fn build_terrain_mesh(
    perimeter: &[Vector2],
    spacing: f32,
    rng: &mut StdRng,
    height_fn: impl Fn(f32, f32) -> f32,
) -> Gd<ArrayMesh> {
    // Build constrained Delaunay triangulation
    let mut cdt = ConstrainedDelaunayTriangulation::<Point2<f64>>::new();

    let perim_points: Vec<Point2<f64>> = perimeter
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

        // Skip degenerate slivers from collinear subdivision vertices.
        // These have near-zero 2D area but become vertical faces in 3D.
        let area2d = ((v1.x - v0.x) * (v2.y - v0.y) - (v2.x - v0.x) * (v1.y - v0.y)).abs();
        if area2d < 1.0 {
            continue;
        }

        let cx = ((v0.x + v1.x + v2.x) / 3.0) as f32;
        let cy = ((v0.y + v1.y + v2.y) / 3.0) as f32;
        if !point_in_polygon(Vector2::new(cx, cy), perimeter) {
            continue;
        }

        for v in [v0, v1, v2] {
            let x = v.x as f32;
            let z = v.y as f32; // 2D y -> 3D z
            let y = height_fn(x, z);

            // Compute normal from height gradient so normals are consistent
            // across cell boundaries (same position = same normal).
            let eps = 0.5;
            let dhdx = (height_fn(x + eps, z) - height_fn(x - eps, z)) / (2.0 * eps);
            let dhdz = (height_fn(x, z + eps) - height_fn(x, z - eps)) / (2.0 * eps);
            st.set_normal(Vector3::new(-dhdx, 1.0, -dhdz).normalized());

            st.set_uv(Vector2::new(x, z));
            st.add_vertex(Vector3::new(x, y, z));
        }
    }
    st.commit().unwrap()
}

/// Build a flat fan mesh from a polygon perimeter at a uniform height.
///
/// Fan triangulation from centroid + boundary vertices. Normals point UP,
/// UVs are world XZ coordinates.
pub fn build_flat_fan_mesh(perimeter: &[Vector2], height: f32) -> Gd<ArrayMesh> {
    let centroid = perimeter.iter().sum::<Vector2>() / perimeter.len() as f32;

    let mut st = SurfaceTool::new_gd();
    st.begin(PrimitiveType::TRIANGLES);
    st.set_color(Color::WHITE);

    for i in 0..perimeter.len() {
        let a = perimeter[i];
        let b = perimeter[(i + 1) % perimeter.len()];

        for &p in &[centroid, a, b] {
            st.set_normal(Vector3::UP);
            st.set_uv(Vector2::new(p.x, p.y));
            st.add_vertex(Vector3::new(p.x, height, p.y));
        }
    }

    st.commit().unwrap()
}

/// Subdivide each edge of a polygon so no segment is longer than `max_spacing`.
///
/// Uses canonical edge direction (always interpolates from lexicographically
/// smaller endpoint) so that two adjacent polygons sharing an edge produce
/// bit-identical intermediate vertices regardless of traversal direction.
pub fn subdivide_perimeter(perimeter: &[Vector2], max_spacing: f32) -> Vec<Vector2> {
    let mut result = Vec::new();
    for i in 0..perimeter.len() {
        let a = perimeter[i];
        let b = perimeter[(i + 1) % perimeter.len()];
        let edge_len = a.distance_to(b);
        let segments = (edge_len / max_spacing).ceil().max(1.0) as usize;
        let forward = (a.x, a.y) <= (b.x, b.y);
        if forward {
            for s in 0..segments {
                let t = s as f32 / segments as f32;
                result.push(a.lerp(b, t));
            }
        } else {
            // Canonical direction is b→a; compute in that direction, mapped to a→b order
            for s in 0..segments {
                let t = (segments - s) as f32 / segments as f32;
                result.push(b.lerp(a, t));
            }
        }
    }
    result
}
