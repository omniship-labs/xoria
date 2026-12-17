class_name XoriaBakedHeights
extends Resource
## The terrain height map (XoriaTerrainHeights) worked out ahead of time from
## the painted lands, so launch skips it. Written by tools/world/bake_terrain.gd;
## a test checks it still matches the lands.

@export var size := 0
@export var heights := PackedFloat32Array()
