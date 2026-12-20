import test from 'node:test'
import assert from 'node:assert/strict'
import { calculateTotalAscent } from '../server/ascent.js'
import { maneuverIndexAt, canopyComparison, avoidsSteepGrade, elevationScale } from '../src/route-metrics.js'

const ascent = (...values) => calculateTotalAscent(values.map(rawElevation => ({ rawElevation })))

test('count the full climb including the last sub-meter increase', () => {
  assert.equal(ascent(0, 2, 2.75), 2.75)
  assert.equal(ascent(0, 2, 1.5, 3, 0, 2), 5)
})

test('ignore noise, downhill stretches and invalid readings', () => {
  assert.equal(ascent(5, 4, 4.8, 4, 4.8, 2), 0)
  assert.equal(ascent(NaN, 2, 5, NaN, 1, 3), 5)
  assert.equal(ascent(), 0)
})

test('keep the next turn visible until it is reached, including nearby turns', () => {
  const turns = [0, 50, 57, 120].map(cumulativeDistanceMeters => ({ cumulativeDistanceMeters }))
  assert.deepEqual([39, 49, 50, 56, 57, 130].map(d => maneuverIndexAt(turns, d)), [0, 0, 1, 1, 2, 3])
})

test('tree cover compares percentage points and preserves unavailable values', () => {
  const base = { treeCoverPercent: 10 }
  assert.equal(canopyComparison({ treeCoverPercent: 15 }, base), '+5 percentage points of tree cover')
  assert.equal(canopyComparison({ treeCoverPercent: null }, base), 'no tree data here')
  assert.equal(canopyComparison({ treeCoverPercent: 0 }, base), '−10 percentage points of tree cover')
})

test('a gentler route can still be steep', () => {
  const base = { maximumGradePercent: 15 }
  for (const grade of [12, 10, null]) assert.equal(avoidsSteepGrade({ maximumGradePercent: grade }, base), false)
  assert.equal(avoidsSteepGrade({ maximumGradePercent: 9 }, base), true)
})

test('flat and low relief plots preserve measured extrema', () => {
  const scale = elevationScale([5, 5])
  assert.equal(scale.min, 5)
  assert.equal(scale.max, 5)
  assert.equal(scale.fraction(5), 0.5)
  assert.equal(elevationScale([3, 5]).fraction(3), 0.3)
})
