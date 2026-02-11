class_name ArrayUtils
extends RefCounted


## Returns a new sorted array without modifying the original.
static func to_sorted(array: Array, comparator: Callable = func(a, b): return a < b) -> Array:
	var copy := array.duplicate()
	copy.sort_custom(comparator)
	return copy
