# Terrain Generation Spec

## Overview

Terrain in this game is generated using a recursive approach to subdividing the world.

A Terraformer function is an individual component of this subdivision process. It is analogous to a react component that takes in the following context:

- `perimeter`: A closed set of edges in XZ space representing the territory boundaries

And outputs the following:

- `meshes`: The final territory meshes
- `objects`: All objects that should be instantiated within the territory, such as trees or houses

The most basic possible layer would simply render the terrain as a flat plane, but they can be arbitrarily complex.

Terraformers can call other Terraformers to generate subterritories. This could, for example, be used to consistently generate a house next to a lake.

It is recommended that a Terraformer function not adjust the perimeter points, as this could lead to seams between territories.

Terraformers can take other parameters as well so long as they are "curried" in. For example:

- `get_height(x, z)`: A function for calculating the natural height of the terrain at any point in 3d space
- `river_curves`: River data that can be used to generate rivers that span multiple territories

However, these will be kept as local as possible to avoid complicating the core idea of a Terraformer function.

## World Config

The hyperparameters of the world are defined in a World Config, which has the following properties:

- `seed`: A random seed for the world generation process. Generating worlds consistently is essential.
- `root_terraformer`: The primary Terraformer to use for the world generation process.
- `save_data`: All save data for the game, so the world can be reconstructed from a save file.
- `world_size`: The size of the world in meters. The world is square, so this is the length of one side.

## General Purpose Terraformers

### Voronoi Terraformer

The Voronoi Terraformer takes in the following data:

- `child_terraformer_configs`: An object consisting of a Terraformer function, how many times to spawn it (ideally), its priority, and the minimum radius of the resulting territory.

In fact, each child terraformer can perform arbitrary validation logic given its parameters. It can also provide a point-placing function to customize where placement attempts are made.

The Voronoi Terraformer generates a Voronoi diagram with the specified number of points. The points are placed using the provided point placing function and validated using the provided validation function.

Rejection sampling is likely the simplest way to place points, so various utilities should be provided to make this easier. For example, detecting whether a point + radius exceeds the perimeter boundaries.

It converts each cell into a `Perimeter` and passes it into the child Terraformer function.

It collects the results from each child Terraformer and combines them into a single output.

It needs a fallback in the case where the rejection sampling fails to place any points.

## Primary Terraformer

The world begins as a square. The primary Terraformer is a Voronoi Terraformer with special case fence logic.

The primary Terraformer first uses a VoronoiTerraformer to generate a number of Voronoi cells of arbitrary secondary Terraformers. One of them, however, is a special case.

The World Boundary Terraformer generates relatively boring terrain, but two layers of them completely surround the rest of the Terraformers.

This ensures a large amount of visible terrain near the world boundary.

Then, a fence mesh (a simple, contiguous plane wall) is generated along the perimeter where world-boundary cells meet non-world-boundary cells.

## Secondary Terraformers

These are the next most important Terraformers.

The particulars will likely vary, but for the purposes of a magical wildlife preserve, the most imporant areas are likely:

- Lakes
- Forests
- Mountains/Plateaus
- Starting area (e.g., Manor House) which always spawns touching a fence
- Monster lairs (e.g., caves) which always spawn far from the starting area

These can be further subdivided as needed into ever more specific Terraformers. When small terrain size becomes a bottleneck, portals can be used to expand the world size.

## Helpful Utilities

Many Terraformers will require similar utilities, and the wheel should not be reinvented for each one.

- Polygon boolean / clipping operations
- Offsetting / insetting (buffer)
- Delaunay triangulation (perhaps "constrained" to allow for arbitrary edges)
- Flood fill (e.g., find all faces within distance 2 of the perimeter)
- Rejection sampling utilities (e.g., does a circle of radius r fit within the perimeter at point p?)
- Edge loop detection
- Signed distance fields (e.g., for generating rivers or paths)
- Half-edge data structure (unless Godot's built in mesh data structure is sufficient for all operations, which would be ideal. MeshDataTool?)
- Medial axis or straight skeleton (e.g., for generating river paths down the middle of a river cell)
