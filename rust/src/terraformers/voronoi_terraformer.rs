use godot::builtin::PackedVector2Array;
use godot::classes::Geometry2D;
use godot::prelude::*;
use rand::rngs::StdRng;
use rand::RngExt;
use spade::handles::VoronoiVertex;
use spade::{DelaunayTriangulation, Point2, Triangulation};

use super::utils::mesh::subdivide_perimeter;
use super::utils::poisson_disk::{bounding_box, point_in_polygon};
use super::{TerraformContext, TerraformResult, Terraformer};

pub struct PlacementState {
    pub perimeter: Vec<Vector2>,
    pub points: Vec<(Vector2, usize)>, // (position, config_index)
}

pub enum PlacementConstraint {
    /// Seed point must be within max_distance of a perimeter edge.
    NearPerimeter { max_distance: f32 },
    /// Seed point must be at least min_distance from any cell of the given config index.
    AwayFromConfig {
        config_index: usize,
        min_distance: f32,
    },
    /// Arbitrary custom constraint.
    Custom(Box<dyn Fn(Vector2, &PlacementState) -> bool>),
}

pub struct VoronoiCellConfig {
    pub terraformer: Box<dyn Terraformer>,
    pub min_radius: f32,
    pub min_count: u32,
    pub max_count: u32,
    pub constraints: Vec<PlacementConstraint>,
}

pub struct VoronoiTerraformer {
    pub cell_configs: Vec<VoronoiCellConfig>,
}

impl Terraformer for VoronoiTerraformer {
    fn terraform(&self, context: &mut TerraformContext) -> TerraformResult {
        let perimeter = &context.perimeter;
        let mut rng = context.rng();

        // 1. Place seed points with priority-based constrained placement
        let seed_points = place_seed_points(perimeter, &self.cell_configs, &mut rng);

        // 2. Build Voronoi cells
        let cells = extract_voronoi_cells(perimeter, &seed_points);

        // 3. Dispatch child terraformers and merge results
        let mut all_meshes = Vec::new();
        let mut all_objects = Vec::new();
        let mut all_splat_paints = Vec::new();

        for (i, (cell_perimeter, config_idx)) in cells.into_iter().enumerate() {
            let subdivided = subdivide_perimeter(&cell_perimeter, context.vertex_spacing_meters);
            let mut child_ctx = context.child(i as u64, subdivided);
            let result = self.cell_configs[config_idx]
                .terraformer
                .terraform(&mut child_ctx);
            all_meshes.extend(result.meshes);
            all_objects.extend(result.objects);
            all_splat_paints.extend(result.splat_paints);
        }

        TerraformResult {
            meshes: all_meshes,
            objects: all_objects,
            splat_paints: all_splat_paints,
        }
    }
}

/// Place seed points using priority-based constrained rejection sampling.
/// Configs are processed in ascending max_count order (rarer types first).
fn place_seed_points(
    perimeter: &[Vector2],
    configs: &[VoronoiCellConfig],
    rng: &mut StdRng,
) -> Vec<(Vector2, usize)> {
    let (bb_min, bb_max) = bounding_box(perimeter);
    let bb_size = bb_max - bb_min;

    // Sort config indices by max_count ascending (priority)
    let mut order: Vec<usize> = (0..configs.len()).collect();
    order.sort_by_key(|&i| configs[i].max_count);

    let mut state = PlacementState {
        perimeter: perimeter.to_vec(),
        points: Vec::new(),
    };

    let max_attempts = 1000;

    for &config_idx in &order {
        let config = &configs[config_idx];
        let mut placed = 0u32;

        for _ in 0..max_attempts {
            if placed >= config.max_count {
                break;
            }

            // Random candidate inside perimeter
            let candidate = Vector2::new(
                bb_min.x + rng.random::<f32>() * bb_size.x,
                bb_min.y + rng.random::<f32>() * bb_size.y,
            );

            if !point_in_polygon(candidate, perimeter) {
                continue;
            }

            // Check min_radius against all existing points
            let too_close = state
                .points
                .iter()
                .any(|(p, _)| p.distance_to(candidate) < config.min_radius);
            if too_close {
                continue;
            }

            // Check all constraints
            if !check_constraints(candidate, &config.constraints, &state) {
                continue;
            }

            state.points.push((candidate, config_idx));
            placed += 1;
        }

        if placed < config.min_count {
            godot_warn!(
                "VoronoiTerraformer: could only place {} of {} minimum for config {}",
                placed,
                config.min_count,
                config_idx
            );
        }
    }

    state.points
}

fn check_constraints(
    candidate: Vector2,
    constraints: &[PlacementConstraint],
    state: &PlacementState,
) -> bool {
    constraints.iter().all(|c| match c {
        PlacementConstraint::NearPerimeter { max_distance } => {
            min_distance_to_perimeter(candidate, &state.perimeter) <= *max_distance
        }
        PlacementConstraint::AwayFromConfig {
            config_index,
            min_distance,
        } => state
            .points
            .iter()
            .filter(|(_, idx)| *idx == *config_index)
            .all(|(p, _)| p.distance_to(candidate) >= *min_distance),
        PlacementConstraint::Custom(f) => f(candidate, state),
    })
}

/// Minimum distance from a point to any edge of the perimeter polygon.
fn min_distance_to_perimeter(point: Vector2, perimeter: &[Vector2]) -> f32 {
    let mut min_dist = f32::MAX;
    for i in 0..perimeter.len() {
        let a = perimeter[i];
        let b = perimeter[(i + 1) % perimeter.len()];
        let dist = point_to_segment_distance(point, a, b);
        min_dist = min_dist.min(dist);
    }
    min_dist
}

fn point_to_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> f32 {
    let ab = b - a;
    let ap = p - a;
    let t = (ap.dot(ab) / ab.dot(ab)).clamp(0.0, 1.0);
    let closest = a + ab * t;
    p.distance_to(closest)
}

/// Extract Voronoi cell polygons from seed points, clipped to the perimeter.
/// Returns (cell_perimeter, config_index) for each valid cell.
fn extract_voronoi_cells(
    perimeter: &[Vector2],
    seed_points: &[(Vector2, usize)],
) -> Vec<(Vec<Vector2>, usize)> {
    if seed_points.is_empty() {
        return Vec::new();
    }

    let (bb_min, bb_max) = bounding_box(perimeter);
    let bb_size = bb_max - bb_min;
    let pad = bb_size.x.max(bb_size.y) * 3.0;

    // Build Delaunay with seed points + sentinels
    let mut dt = DelaunayTriangulation::<Point2<f64>>::new();

    // Track which Delaunay vertex index maps to which seed point
    let mut vertex_to_seed: Vec<Option<usize>> = Vec::new();

    for (i, (p, _)) in seed_points.iter().enumerate() {
        dt.insert(Point2::new(p.x as f64, p.y as f64))
            .expect("Failed to insert seed point");
        vertex_to_seed.push(Some(i));
    }

    // Sentinel points (not mapped to any seed)
    let cx = (bb_min.x + bb_max.x) / 2.0;
    let cy = (bb_min.y + bb_max.y) / 2.0;
    for sentinel in [
        Point2::new((cx - pad) as f64, (cy - pad) as f64),
        Point2::new((cx + pad) as f64, (cy - pad) as f64),
        Point2::new((cx + pad) as f64, (cy + pad) as f64),
        Point2::new((cx - pad) as f64, (cy + pad) as f64),
    ] {
        dt.insert(sentinel).expect("Failed to insert sentinel");
        vertex_to_seed.push(None);
    }

    // Extract Voronoi cells
    let mut cells = Vec::new();
    let perimeter_packed = vec_to_packed(perimeter);

    for face in dt.voronoi_faces() {
        // Find which seed point this face corresponds to
        let delaunay_vertex = face.as_delaunay_vertex();
        let vertex_pos = delaunay_vertex.position();

        // Look up seed index by matching position
        let seed_idx = seed_points.iter().position(|(p, _)| {
            (p.x as f64 - vertex_pos.x).abs() < 1e-6 && (p.y as f64 - vertex_pos.y).abs() < 1e-6
        });

        let seed_idx = match seed_idx {
            Some(idx) => idx,
            None => continue, // sentinel point, skip
        };

        // Collect Voronoi cell polygon vertices from circumcenters
        let mut polygon = Vec::new();
        let mut has_outer = false;

        for edge in face.adjacent_edges() {
            match edge.from() {
                VoronoiVertex::Inner(v) => {
                    let cc = v.circumcenter();
                    polygon.push(Vector2::new(cc.x as f32, cc.y as f32));
                }
                VoronoiVertex::Outer(_) => {
                    has_outer = true;
                    break;
                }
            }
        }

        if has_outer || polygon.len() < 3 {
            continue;
        }

        // Clip cell polygon against the world perimeter
        let cell_packed = vec_to_packed(&polygon);
        let mut geom = Geometry2D::singleton();
        let clipped = geom.intersect_polygons(&cell_packed, &perimeter_packed);

        if clipped.len() > 0 {
            let clipped_poly = clipped.at(0);
            let mut cell_perimeter = Vec::with_capacity(clipped_poly.len());
            for j in 0..clipped_poly.len() {
                cell_perimeter.push(clipped_poly[j]);
            }
            if cell_perimeter.len() >= 3 {
                let (_, config_idx) = seed_points[seed_idx];
                cells.push((cell_perimeter, config_idx));
            }
        }
    }

    cells
}

fn vec_to_packed(points: &[Vector2]) -> PackedVector2Array {
    let mut packed = PackedVector2Array::new();
    for &p in points {
        packed.push(p);
    }
    packed
}
