use godot::builtin::PackedVector2Array;
use godot::classes::Geometry2D;
use godot::prelude::*;
use rand::rngs::StdRng;
use rand::RngExt;
use spade::handles::VoronoiVertex;
use spade::{DelaunayTriangulation, Point2, Triangulation};

use super::splat_map::{weights_for, TerrainMaterial};
use super::utils::mesh::subdivide_perimeter;
use super::utils::poisson_disk::{bounding_box, point_in_polygon};
use super::{SplatPaint, TerraformContext, TerraformMesh, TerraformResult, Terraformer};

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

        // 2. Build shared Delaunay triangulation
        let (dt, num_seeds) = build_delaunay(perimeter, &seed_points);

        // 3. Extract Voronoi cells and interior edges
        let cells = extract_voronoi_cells(perimeter, &seed_points, &dt);
        let path_edges = extract_voronoi_edges(perimeter, &seed_points, &dt, num_seeds);

        // 4. Dispatch child terraformers and merge results
        let mut all_meshes: Vec<TerraformMesh> = Vec::new();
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

        // 5. Paint dirt along path edges (after cell paints so paths overwrite)
        let edge_paints = generate_edge_splat_paints(
            &path_edges,
            context.path_width_meters,
            context.splat_map_resolution,
            perimeter,
        );
        all_splat_paints.extend(edge_paints);

        TerraformResult {
            meshes: all_meshes,
            objects: all_objects,
            splat_paints: all_splat_paints,
            path_edges,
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

            // Check min_radius against all existing points, respecting
            // the larger radius of either the candidate or the neighbor.
            let too_close = state.points.iter().any(|(p, other_idx)| {
                let required = config.min_radius.max(configs[*other_idx].min_radius);
                p.distance_to(candidate) < required
            });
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

/// Build a Delaunay triangulation from seed points plus sentinel points.
/// Returns (triangulation, num_real_seeds).
fn build_delaunay(
    perimeter: &[Vector2],
    seed_points: &[(Vector2, usize)],
) -> (DelaunayTriangulation<Point2<f64>>, usize) {
    let (bb_min, bb_max) = bounding_box(perimeter);
    let bb_size = bb_max - bb_min;
    let pad = bb_size.x.max(bb_size.y) * 3.0;

    let mut dt = DelaunayTriangulation::<Point2<f64>>::new();

    for (p, _) in seed_points {
        dt.insert(Point2::new(p.x as f64, p.y as f64))
            .expect("Failed to insert seed point");
    }

    let num_seeds = seed_points.len();

    // Sentinel points far outside the perimeter
    let cx = (bb_min.x + bb_max.x) / 2.0;
    let cy = (bb_min.y + bb_max.y) / 2.0;
    for sentinel in [
        Point2::new((cx - pad) as f64, (cy - pad) as f64),
        Point2::new((cx + pad) as f64, (cy - pad) as f64),
        Point2::new((cx + pad) as f64, (cy + pad) as f64),
        Point2::new((cx - pad) as f64, (cy + pad) as f64),
    ] {
        dt.insert(sentinel).expect("Failed to insert sentinel");
    }

    (dt, num_seeds)
}

/// Extract Voronoi cell polygons from seed points, clipped to the perimeter.
/// Skips Clipper for cells fully inside the perimeter to prevent seam artifacts.
/// Returns (cell_perimeter, config_index) for each valid cell.
fn extract_voronoi_cells(
    perimeter: &[Vector2],
    seed_points: &[(Vector2, usize)],
    dt: &DelaunayTriangulation<Point2<f64>>,
) -> Vec<(Vec<Vector2>, usize)> {
    if seed_points.is_empty() {
        return Vec::new();
    }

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

        // Skip Clipper for cells fully inside the perimeter (prevents seam artifacts
        // from Clipper's float->int->float round-trip removing near-collinear vertices)
        let all_inside = polygon.iter().all(|v| point_in_polygon(*v, perimeter));
        let cell_perimeter = if all_inside {
            polygon
        } else {
            // Clip cell polygon against the world perimeter
            let cell_packed = vec_to_packed(&polygon);
            let mut geom = Geometry2D::singleton();
            let clipped = geom.intersect_polygons(&cell_packed, &perimeter_packed);

            if clipped.is_empty() {
                continue;
            }
            let clipped_poly = clipped.at(0);
            let mut result = Vec::with_capacity(clipped_poly.len());
            for j in 0..clipped_poly.len() {
                result.push(clipped_poly[j]);
            }
            result
        };

        if cell_perimeter.len() >= 3 {
            let (_, config_idx) = seed_points[seed_idx];
            cells.push((cell_perimeter, config_idx));
        }
    }

    cells
}

/// Extract interior Voronoi edges (shared boundaries between real seed cells).
/// Only includes edges where both endpoints are Inner vertices and the dual
/// Delaunay edge connects two real seed points (not sentinels).
fn extract_voronoi_edges(
    perimeter: &[Vector2],
    seed_points: &[(Vector2, usize)],
    dt: &DelaunayTriangulation<Point2<f64>>,
    num_seeds: usize,
) -> Vec<[Vector2; 2]> {
    if seed_points.is_empty() {
        return Vec::new();
    }

    let mut edges = Vec::new();

    for voronoi_edge in dt.undirected_voronoi_edges() {
        let [from, to] = voronoi_edge.vertices();

        // Both endpoints must be Inner (have circumcenters)
        let (from_pos, to_pos) = match (from, to) {
            (VoronoiVertex::Inner(f1), VoronoiVertex::Inner(f2)) => {
                let p1 = f1.circumcenter();
                let p2 = f2.circumcenter();
                (
                    Vector2::new(p1.x as f32, p1.y as f32),
                    Vector2::new(p2.x as f32, p2.y as f32),
                )
            }
            _ => continue,
        };

        // The dual Delaunay edge must connect two real seeds (not sentinels)
        let delaunay_edge = voronoi_edge.as_delaunay_edge();
        let [v_from, v_to] = delaunay_edge.vertices();
        let idx_from = v_from.fix().index();
        let idx_to = v_to.fix().index();

        if idx_from >= num_seeds || idx_to >= num_seeds {
            continue;
        }

        // Both edge endpoints must be inside the world perimeter
        if !point_in_polygon(from_pos, perimeter) || !point_in_polygon(to_pos, perimeter) {
            continue;
        }

        edges.push([from_pos, to_pos]);
    }

    edges
}

/// Generate splat paints along path edges to paint dirt on the splat map.
fn generate_edge_splat_paints(
    edges: &[[Vector2; 2]],
    path_width: f32,
    splat_resolution: i32,
    perimeter: &[Vector2],
) -> Vec<SplatPaint> {
    let (bb_min, bb_max) = bounding_box(perimeter);
    let world_size = bb_max - bb_min;
    let pixel_size = world_size.x.max(world_size.y) / splat_resolution as f32;
    let half_width = path_width / 2.0;
    let dirt = weights_for(TerrainMaterial::Dirt);

    let mut paints = Vec::new();

    for &[from, to] in edges {
        let edge_vec = to - from;
        let edge_len = edge_vec.length();
        if edge_len < 1e-6 {
            continue;
        }
        let edge_dir = edge_vec / edge_len;
        let edge_normal = Vector2::new(-edge_dir.y, edge_dir.x);

        // Walk along the edge in pixel-sized steps
        let along_steps = (edge_len / pixel_size).ceil() as i32;
        let across_steps = (path_width / pixel_size).ceil() as i32;

        for along_i in 0..=along_steps {
            let t = along_i as f32 / along_steps as f32;
            let center = from + edge_vec * t;

            for across_i in 0..=across_steps {
                let offset = (across_i as f32 / across_steps as f32 - 0.5) * path_width;
                if offset.abs() > half_width {
                    continue;
                }
                let world_pos = center + edge_normal * offset;
                paints.push(SplatPaint {
                    world_pos,
                    weights: dirt,
                });
            }
        }
    }

    paints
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

fn vec_to_packed(points: &[Vector2]) -> PackedVector2Array {
    let mut packed = PackedVector2Array::new();
    for &p in points {
        packed.push(p);
    }
    packed
}
