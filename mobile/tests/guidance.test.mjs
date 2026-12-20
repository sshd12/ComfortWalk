import test from 'node:test'
import assert from 'node:assert/strict'
import { makeGuidance, routeMeters } from '../src/guidance.js'

const route = {
  distanceMeters:200,
  maneuvers:[{modifier:'right',instruction:'Turn right',cumulativeDistanceMeters:100}],
  crosswalks:[{lon:25},{lon:49},{lon:70,lat:35}]
}
const hit = (progressMeters, distanceToRouteMeters=0) => ({progressMeters,distanceToRouteMeters,totalDistanceMeters:100})
const create = () => makeGuidance(route, p => hit(p.longitude,p.latitude))
const fix = {coords:{accuracy:5},timestamp:10000}
test('route scale and alert range', () => {
  const next = create()
  assert.equal(routeMeters(hit(25),route),50)
  assert.equal(next(hit(12),fix,10000),null)
  assert.equal(next(hit(13),fix,10000).title,'Crossing ahead')
  assert.equal(next(hit(14),fix,10000).alert,false)
})
test('one alert for a turn beside a crossing, including after GPS jitter', () => {
  const next = create()
  assert.deepEqual(next(hit(40),fix,10000),{title:'Turn right',at:100,crossing:true,alert:true})
  assert.equal(next(hit(51),fix,10000),null)
  assert.equal(next(hit(49),fix,10000).alert,false)
  assert.equal(next(hit(68),fix,10000),null)
})
test('stale, inaccurate, missing and off-route fixes do not consume the alert', () => {
  const next = create()
  assert.equal(next(hit(40),null,10000),null)
  assert.equal(next(hit(40),fix,30000),null)
  assert.equal(next(hit(40),{...fix,coords:{accuracy:55}},10000),null)
  assert.equal(next(hit(40,50),fix,10000),null)
  assert.equal(next(hit(40),fix,10000).alert,true)
})
