const CANOPY_COMFORT_STRENGTH = 0.25

// ---- Comfort route preferences (set by the sliders, each 0 to 1) ----
// Defaults: hills 0.5 -> 70% hill effort / 30% distance (see makeComfortWeights),
//   shade 0.5 -> strength 0.25, crossings 0 -> crosswalks are not penalised.
export const DEFAULT_PREFERENCES = { shade: 0.5, hills: 0.5, crossings: 0, accessible: false }
const MAX_CANOPY_COMFORT_STRENGTH = 0.5
// Hill share of the comfort cost at the default slider (hills = 0.5).
// hillWeight = HILL_WEIGHT_MIN + HILL_WEIGHT_RANGE * hills -> 0.4 .. 1.0
const HILL_WEIGHT_MIN = 0.4
const HILL_WEIGHT_RANGE = 0.6

// ---- Guardrails: the Comfort route may not stray too far from Shortest ----
// Allowed extra distance = 12% + 30% * shade slider (27% at default).
// Allowed extra climb    = 10% + 24% * (1 - hills slider) (22% at default),
// plus a small absolute allowance so very flat routes are not over-policed.
const GUARD_DISTANCE_BASE = 0.12
const GUARD_DISTANCE_PER_SHADE = 0.3
const GUARD_CLIMB_BASE = 0.1
const GUARD_CLIMB_PER_HILL_TOLERANCE = 0.24
const GUARD_CLIMB_SLACK_METERS = 3

// Shade floor: Comfort may lose at most (1 - shadeSlider)^2 of Shortest's
// tree cover (25% at default, none at max, no limit at 0), minus 1 point.
const GUARD_SHADE_SLACK = 0.01
// Cap for the temporary shade boost used when easing for shade.
const EASING_MAX_SHADE_STRENGTH = 0.6
// Extra cost, in "meters of walking", of one crosswalk at slider = 1.
const CROSSING_MAX_PENALTY_METERS = 150

export function normalizePreferences(raw) {
  const read = (value, fallback) => {
    if (value == null || value === '') return fallback
    const number = Number(value)

    return Number.isFinite(number)
      ? Math.min(1, Math.max(0, number))
      : fallback
  }

  return {
    shade: read(raw?.shade, DEFAULT_PREFERENCES.shade),
    hills: read(raw?.hills, DEFAULT_PREFERENCES.hills),
    crossings: read(raw?.crossings, DEFAULT_PREFERENCES.crossings),
    accessible: raw?.accessible === true
  }
}

export function makeComfortWeights(preferences, easing = null) {
  // easing is used by the guardrail retries:
  //   prefScale     scales the shade and crosswalk preferences down,
  //   hillBoost     adds to the hill weight,
  //   crossingScale scales only the crosswalk preference,
  //   shadeBoost    adds to the shade strength (capped).
  const prefScale = easing?.prefScale ?? 1
  const hillBoost = easing?.hillBoost ?? 0
  const crossingScale = easing?.crossingScale ?? 1
  const shadeBoost = easing?.shadeBoost ?? 0
  const shade = preferences.shade * prefScale

  const baseShadeStrength =
    shade <= 0.5
      ? CANOPY_COMFORT_STRENGTH * (shade / 0.5)
      : CANOPY_COMFORT_STRENGTH +
        ((shade - 0.5) / 0.5) *
          (MAX_CANOPY_COMFORT_STRENGTH - CANOPY_COMFORT_STRENGTH)

  const shadeStrength = shadeBoost > 0 && shade > 0
    ? Math.min(
        EASING_MAX_SHADE_STRENGTH,
        baseShadeStrength + shadeBoost
      )
    : baseShadeStrength

  const hillWeight = Math.min(
    1,
    HILL_WEIGHT_MIN +
      HILL_WEIGHT_RANGE * preferences.hills +
      hillBoost
  )

  return {
    accessible: preferences.accessible === true,
    distance: 1 - hillWeight,
    hill: hillWeight,
    shade: shadeStrength,
    crossingPenalty:
      preferences.crossings *
      prefScale *
      crossingScale *
      CROSSING_MAX_PENALTY_METERS
  }
}

export function getComfortLimits(preferences, shortestRoute) {
  const maxDistance =
    shortestRoute.distanceMeters *
    (1 +
      GUARD_DISTANCE_BASE +
      GUARD_DISTANCE_PER_SHADE * preferences.shade +
      (preferences.accessible ? 0.25 : 0))

  const maxClimb =
    shortestRoute.totalAscentMeters *
      (1 +
        GUARD_CLIMB_BASE +
        GUARD_CLIMB_PER_HILL_TOLERANCE * (1 - preferences.hills)) +
    GUARD_CLIMB_SLACK_METERS

  const allowedShadeLoss =
    (1 - preferences.shade) ** 2

  const minTreeCoverPercent = Math.max(
    0,
    (Number(shortestRoute.treeCoverPercent) || 0) *
      (1 - allowedShadeLoss) -
      GUARD_SHADE_SLACK * 100
  )

  return { maxDistance, maxClimb, minTreeCoverPercent }
}


export function comfortEdgeCost(distance, effort, canopyRatio, multiplier, weights) {
  const shade = Math.max(0, Math.min(1, Number(canopyRatio) || 0))
  const cost = weights.distance * distance + weights.hill * effort
  return cost * multiplier * (1 - weights.shade * shade)
}

export function describeComfort(preferences, shortest) {
  const weights = makeComfortWeights(preferences)
  const limits = getComfortLimits(preferences, shortest)
  return {
    weights: {
      distance: weights.distance, hill: weights.hill, shade: weights.shade,
      crossingPenaltyMeters: weights.crossingPenalty
    },
    limits: {
      maxDistanceMeters: limits.maxDistance,
      maxClimbMeters: limits.maxClimb,
      minTreeCoverPercent: limits.minTreeCoverPercent
    }
  }
}
