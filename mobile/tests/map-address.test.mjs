import test from 'node:test'
import assert from 'node:assert/strict'
import { mapAddress } from '../src/map-address.js'

test('a street address takes priority over a business name', () => {
  assert.equal(mapAddress({ properties: {
    name: 'Cafe', housenumber: '12', street: 'Market Street', city: 'San Francisco'
  }}), '12 Market Street, San Francisco')
})

test('unnumbered locations show streets or landmarks without raw coordinates', () => {
  assert.equal(mapAddress({ properties: { street: 'Market Street' } }), 'Market Street')
  assert.equal(mapAddress({ properties: { name: 'Union Square', city: 'San Francisco' } }), 'Union Square, San Francisco')
  assert.equal(mapAddress(undefined), '')
})
