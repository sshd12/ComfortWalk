import { test } from 'node:test'
import assert from 'node:assert/strict'
import { DEFAULT_PREFERENCES, normalizePreferences, makeComfortWeights, describeComfort, comfortEdgeCost } from '../server/comfort.js'

test('weights are monotonic across every slider step and match the displayed defaults', () => {
  const prefs = normalizePreferences({ shade: null, hills: '', crossings: -1 })
  assert.deepEqual(prefs, DEFAULT_PREFERENCES)
  const model = describeComfort(prefs, { distanceMeters: 1000, totalAscentMeters: 10, treeCoverPercent: 20 })
  assert.equal(model.weights.hill, .7)
  assert.equal(model.weights.shade, .25)
  assert.equal(model.weights.crossingPenaltyMeters, 0)
  assert.equal(model.limits.minTreeCoverPercent, 14)
  for (let i = 0; i <= 20; i++) {
    const value = i / 20
    const w = makeComfortWeights({ shade: value, hills: value, crossings: value })
    assert.equal(w.hill + w.distance, 1)
    assert.equal(w.shade, value / 2)
    assert.equal(w.crossingPenalty, 150 * value)
    assert.equal(w.hill, .4 + .6 * value)
  }
})

test('zero shade stays disabled during retries, and full canopy has bounded savings', () => {
  const off = makeComfortWeights({ ...DEFAULT_PREFERENCES, shade: 0 }, { shadeBoost: .3 })
  assert.equal(comfortEdgeCost(100, 100, 1, 1, off), 100)
  const on = makeComfortWeights({ ...DEFAULT_PREFERENCES, shade: 1 })
  assert.equal(comfortEdgeCost(100, 100, 1, 1, on), 50)
  assert.equal(comfortEdgeCost(100, 100, 0, 2, on), 200)
})
