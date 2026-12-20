import test from 'node:test'
import assert from 'node:assert/strict'
import { dismissSearchKeyboard, draggedSheetHeight, nearestSheetDetent, readIntroSeen, writeIntroSeen } from '../src/mobile-ui.js'
test('search selection dismisses focused search input', () => {
  let count = 0
  assert.equal(dismissSearchKeyboard({ activeElement: { matches: q => q === '.search-wrapper input', blur: () => count++ } }), true)
  assert.equal(count, 1)
})
test('other controls are not blurred', () => {
  assert.equal(dismissSearchKeyboard({ activeElement: { matches: () => false, blur: assert.fail } }), false)
  assert.equal(dismissSearchKeyboard({}), false)
})
const stops = { collapsed: 60, normal: 380, expanded: 820 }
test('sheet follows the finger continuously in both directions', () => {
  assert.equal(draggedSheetHeight(380, 500, 450, 60, 820), 430)
  assert.equal(draggedSheetHeight(380, 500, 300, 60, 820), 580)
  assert.equal(draggedSheetHeight(380, 500, 600, 60, 820), 280)
})
test('sheet never moves beyond its end stops', () => {
  assert.equal(draggedSheetHeight(380, 500, -500, 60, 820), 820)
  assert.equal(draggedSheetHeight(380, 500, 1000, 60, 820), 60)
})
test('slow release settles to the nearest of all three detents', () => {
  assert.equal(nearestSheetDetent(100, 0, stops), 'collapsed')
  assert.equal(nearestSheetDetent(420, 0, stops), 'normal')
  assert.equal(nearestSheetDetent(710, 0, stops), 'expanded')
})
test('quick flick projects in the direction of movement', () => {
  assert.equal(nearestSheetDetent(500, 1, stops), 'expanded')
  assert.equal(nearestSheetDetent(300, -1, stops), 'collapsed')
})
test('intro is shown once and remembers the existing v1 storage key', () => {
  const values = new Map()
  const storage = { getItem: key => values.get(key), setItem: (key, value) => values.set(key, value) }
  assert.equal(readIntroSeen(storage), false)
  writeIntroSeen(storage)
  assert.equal(values.get('comfortwalk.introSeen.v1'), '1')
  assert.equal(readIntroSeen(storage), true)
})
test('unavailable storage does not crash app', () => {
  const blocked = { getItem() { throw Error('blocked') }, setItem() { throw Error('blocked') } }
  assert.equal(readIntroSeen(blocked), false)
  assert.doesNotThrow(() => writeIntroSeen(blocked))
})
