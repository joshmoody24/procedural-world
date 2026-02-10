# Generation Pipeline

This module builds a preserve in a few deterministic stages. The steps below are
intended to be read alongside `generation/PreserveGenerator.gd`.

1. Fence polygon: `PointPlacer.generate_fence_polygon` creates the outer bounds.
2. Territory points: `PointPlacer.place_points` uses type constraints to place seeds.
3. Power diagram: `VoronoiSolver.compute_cells` clips weighted cells to the fence.
4. Boundaries: `BoundaryExtractor.extract_boundaries` classifies shared vs fence edges.
5. Insets and paths: `BoundaryExtractor.compute_inset_and_paths` builds inset cells,
   path strips, and junction fill polygons.
6. Mesh build: `MeshBuilder` creates territory, path, and fence meshes that share
   edge subdivisions for watertight joins.

Key invariant: edge and vertex keys use `GeometryUtils.edge_key` and
`GeometryUtils.vertex_key` for consistent hashing across modules.
