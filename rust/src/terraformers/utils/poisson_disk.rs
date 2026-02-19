use godot::prelude::*;
use rand::rngs::StdRng;
use rand::RngExt;

/// Generates Poisson disk samples inside a polygon using Bridson's algorithm.
/// Points are spaced at least `spacing` meters apart.
pub fn poisson_disk_sample(perimeter: &[Vector2], spacing: f32, rng: &mut StdRng) -> Vec<Vector2> {
    let cell_size = spacing / std::f32::consts::SQRT_2;
    let k = 30; // candidate attempts per active point
    let min_boundary_dist = spacing * 0.1;

    // Compute AABB
    let (min, max) = bounding_box(perimeter);
    let size = max - min;

    let grid_w = (size.x / cell_size).ceil().max(1.0) as usize;
    let grid_h = (size.y / cell_size).ceil().max(1.0) as usize;
    let mut grid: Vec<Option<usize>> = vec![None; grid_w * grid_h];

    let mut points: Vec<Vector2> = Vec::new();
    let mut active: Vec<usize> = Vec::new();

    // Seed with centroid
    let centroid = perimeter.iter().sum::<Vector2>() / perimeter.len() as f32;
    let seed_point = if point_in_polygon(centroid, perimeter) {
        centroid
    } else {
        // Rejection-sample a starting point inside the polygon
        loop {
            let p = Vector2::new(
                min.x + rng.random::<f32>() * size.x,
                min.y + rng.random::<f32>() * size.y,
            );
            if point_in_polygon(p, perimeter) {
                break p;
            }
        }
    };

    insert_point(
        seed_point,
        &mut points,
        &mut active,
        &mut grid,
        min,
        cell_size,
        grid_w,
    );

    while let Some(&active_idx) = active.last() {
        let center = points[active_idx];
        let mut found = false;

        for _ in 0..k {
            let angle = rng.random::<f32>() * std::f32::consts::TAU;
            let radius = spacing + rng.random::<f32>() * spacing;
            let candidate = Vector2::new(
                center.x + radius * angle.cos(),
                center.y + radius * angle.sin(),
            );

            if !point_in_polygon(candidate, perimeter) {
                continue;
            }

            // Reject points too close to the boundary to prevent degenerate triangles
            if min_distance_to_boundary(candidate, perimeter) < min_boundary_dist {
                continue;
            }

            let gx = ((candidate.x - min.x) / cell_size) as isize;
            let gy = ((candidate.y - min.y) / cell_size) as isize;
            if gx < 0 || gy < 0 || gx >= grid_w as isize || gy >= grid_h as isize {
                continue;
            }

            if has_neighbor_within(
                &points, &grid, candidate, spacing, min, cell_size, grid_w, grid_h,
            ) {
                continue;
            }

            insert_point(
                candidate,
                &mut points,
                &mut active,
                &mut grid,
                min,
                cell_size,
                grid_w,
            );
            found = true;
            break;
        }

        if !found {
            active.swap_remove(active.iter().position(|&i| i == active_idx).unwrap());
        }
    }

    points
}

fn insert_point(
    p: Vector2,
    points: &mut Vec<Vector2>,
    active: &mut Vec<usize>,
    grid: &mut [Option<usize>],
    min: Vector2,
    cell_size: f32,
    grid_w: usize,
) {
    let idx = points.len();
    points.push(p);
    active.push(idx);
    let gx = ((p.x - min.x) / cell_size) as usize;
    let gy = ((p.y - min.y) / cell_size) as usize;
    grid[gy * grid_w + gx] = Some(idx);
}

fn has_neighbor_within(
    points: &[Vector2],
    grid: &[Option<usize>],
    candidate: Vector2,
    spacing: f32,
    min: Vector2,
    cell_size: f32,
    grid_w: usize,
    grid_h: usize,
) -> bool {
    let gx = ((candidate.x - min.x) / cell_size) as isize;
    let gy = ((candidate.y - min.y) / cell_size) as isize;
    let spacing_sq = spacing * spacing;

    for dy in -2..=2 {
        for dx in -2..=2 {
            let nx = gx + dx;
            let ny = gy + dy;
            if nx < 0 || ny < 0 || nx >= grid_w as isize || ny >= grid_h as isize {
                continue;
            }
            if let Some(idx) = grid[ny as usize * grid_w + nx as usize] {
                let diff = points[idx] - candidate;
                if diff.x * diff.x + diff.y * diff.y < spacing_sq {
                    return true;
                }
            }
        }
    }
    false
}

/// Ray-casting point-in-polygon test.
pub fn point_in_polygon(point: Vector2, polygon: &[Vector2]) -> bool {
    let mut inside = false;
    let n = polygon.len();
    let mut j = n - 1;
    for i in 0..n {
        let pi = polygon[i];
        let pj = polygon[j];
        if ((pi.y > point.y) != (pj.y > point.y))
            && (point.x < (pj.x - pi.x) * (point.y - pi.y) / (pj.y - pi.y) + pi.x)
        {
            inside = !inside;
        }
        j = i;
    }
    inside
}

pub fn bounding_box(polygon: &[Vector2]) -> (Vector2, Vector2) {
    let mut min = polygon[0];
    let mut max = polygon[0];
    for &p in &polygon[1..] {
        min.x = min.x.min(p.x);
        min.y = min.y.min(p.y);
        max.x = max.x.max(p.x);
        max.y = max.y.max(p.y);
    }
    (min, max)
}

fn min_distance_to_boundary(point: Vector2, perimeter: &[Vector2]) -> f32 {
    let mut min_dist = f32::MAX;
    for i in 0..perimeter.len() {
        let a = perimeter[i];
        let b = perimeter[(i + 1) % perimeter.len()];
        let ab = b - a;
        let t = ((point - a).dot(ab) / ab.dot(ab)).clamp(0.0, 1.0);
        let closest = a + ab * t;
        min_dist = min_dist.min(point.distance_to(closest));
    }
    min_dist
}
