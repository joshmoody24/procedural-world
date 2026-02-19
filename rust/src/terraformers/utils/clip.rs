use godot::classes::mesh::PrimitiveType;
use godot::classes::{ArrayMesh, SurfaceTool};
use godot::prelude::*;

/// Returns the portion of `mesh` on the positive side of `plane`.
/// Triangles fully on the positive side pass through unchanged.
/// Triangles crossing the plane are split at the intersection line,
/// with vertex positions, normals, and UVs interpolated.
/// Triangles fully on the negative side are discarded.
pub fn clip_mesh(mesh: &Gd<ArrayMesh>, plane: Plane) -> Gd<ArrayMesh> {
    let arrays = mesh.surface_get_arrays(0);
    let positions: PackedVector3Array = arrays.at(0).to();
    let normals: PackedVector3Array = arrays.at(1).to();
    let uvs: PackedVector2Array = arrays.at(4).to();

    let mut st = SurfaceTool::new_gd();
    st.begin(PrimitiveType::TRIANGLES);
    st.set_color(Color::WHITE);

    let tri_count = positions.len() / 3;
    for tri in 0..tri_count {
        let i0 = tri * 3;
        let verts = [
            Vertex {
                pos: positions[i0],
                normal: normals[i0],
                uv: uvs[i0],
            },
            Vertex {
                pos: positions[i0 + 1],
                normal: normals[i0 + 1],
                uv: uvs[i0 + 1],
            },
            Vertex {
                pos: positions[i0 + 2],
                normal: normals[i0 + 2],
                uv: uvs[i0 + 2],
            },
        ];

        let dists = [
            plane_distance(&plane, verts[0].pos),
            plane_distance(&plane, verts[1].pos),
            plane_distance(&plane, verts[2].pos),
        ];

        let above = [dists[0] >= 0.0, dists[1] >= 0.0, dists[2] >= 0.0];
        let above_count = above.iter().filter(|&&a| a).count();

        match above_count {
            3 => {
                emit_tri(&mut st, &verts[0], &verts[1], &verts[2]);
            }
            0 => {}
            1 => {
                // One vertex above — find it, emit 1 triangle
                let solo = above.iter().position(|&a| a).unwrap();
                let a = solo;
                let b = (solo + 1) % 3;
                let c = (solo + 2) % 3;

                let ab = lerp_vertex(&verts[a], &verts[b], edge_t(dists[a], dists[b]));
                let ac = lerp_vertex(&verts[a], &verts[c], edge_t(dists[a], dists[c]));
                emit_tri(&mut st, &verts[a], &ab, &ac);
            }
            2 => {
                // Two vertices above — find the one below, emit 2 triangles (quad)
                let solo = above.iter().position(|&a| !a).unwrap();
                let a = (solo + 1) % 3; // above
                let b = (solo + 2) % 3; // above
                let c = solo; // below

                let ca = lerp_vertex(&verts[c], &verts[a], edge_t(dists[c], dists[a]));
                let cb = lerp_vertex(&verts[c], &verts[b], edge_t(dists[c], dists[b]));
                emit_tri(&mut st, &verts[a], &verts[b], &cb);
                emit_tri(&mut st, &verts[a], &cb, &ca);
            }
            _ => unreachable!(),
        }
    }

    st.commit().unwrap()
}

struct Vertex {
    pos: Vector3,
    normal: Vector3,
    uv: Vector2,
}

fn plane_distance(plane: &Plane, point: Vector3) -> f32 {
    plane.normal.dot(point) - plane.d
}

fn edge_t(d_from: f32, d_to: f32) -> f32 {
    d_from / (d_from - d_to)
}

fn lerp_vertex(a: &Vertex, b: &Vertex, t: f32) -> Vertex {
    Vertex {
        pos: a.pos.lerp(b.pos, t),
        normal: a.normal.lerp(b.normal, t).normalized(),
        uv: a.uv.lerp(b.uv, t),
    }
}

fn emit_tri(st: &mut Gd<SurfaceTool>, a: &Vertex, b: &Vertex, c: &Vertex) {
    for v in [a, b, c] {
        st.set_normal(v.normal);
        st.set_uv(v.uv);
        st.add_vertex(v.pos);
    }
}
