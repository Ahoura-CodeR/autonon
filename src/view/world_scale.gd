class_name WorldScale
extends RefCounted
## Shared visual scale contract. Simulation coordinates remain in one-unit map tiles.
## Each two-tile road strip contains two one-tile traffic lanes.

const MAP_UNIT := 1.0
const ROAD_LANE_WIDTH := 1.0

# Vehicle dimensions are deliberately constrained to one lane, with a small side clearance.
const VEHICLE_BODY_SIZE := Vector3(0.74, 0.28, 1.72)
const VEHICLE_CAB_SIZE := Vector3(0.62, 0.30, 0.76)
const VEHICLE_BODY_CENTER_Y := 0.25
const VEHICLE_CAB_CENTER := Vector3(0.0, 0.52, -0.10)
const VEHICLE_WHEEL_RADIUS := 0.12
const VEHICLE_WHEEL_WIDTH := 0.10
const VEHICLE_WHEEL_X := 0.36
const VEHICLE_WHEEL_Z := 0.55
const VEHICLE_WHEEL_Y := 0.13
const VEHICLE_OVERALL_WIDTH := (VEHICLE_WHEEL_X + VEHICLE_WHEEL_WIDTH * 0.5) * 2.0
const VEHICLE_OVERALL_LENGTH := VEHICLE_BODY_SIZE.z + 0.035
const VEHICLE_OVERALL_HEIGHT := 0.67

# The porch/awning may project beyond the facade only into the building's own lot.
static func front_clearance(lot_depth: float, facade_depth: float, inset: float = 0.04) -> float:
	return maxf(0.0, (lot_depth - facade_depth) * 0.5 - inset)

static func bounded_front_extension(lot_depth: float, facade_depth: float, requested: float, inset: float = 0.04) -> float:
	return minf(maxf(0.0, requested), front_clearance(lot_depth, facade_depth, inset))

static func vehicle_fits_lane(lane_width: float = ROAD_LANE_WIDTH) -> bool:
	return VEHICLE_OVERALL_WIDTH < lane_width
