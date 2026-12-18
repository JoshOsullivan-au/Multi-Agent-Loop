#!/bin/bash
# workflows/review-panel.js: runs the script with stub agents.
. "$(dirname "$0")/lib.sh"
command -v node >/dev/null 2>&1 || { echo "node is not installed"; exit 77; }
cat >"$WORK/drive.mjs" <<'JS'
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'
const src = readFileSync(process.argv[2], 'utf8')
assert.ok(src.startsWith('export const meta = {'), 'meta comes first')
assert.ok(!/Date\.now|Math\.random|new Date\(\)|\bimport\b|\brequire\(/.test(src), 'not allowed in a workflow')
const AsyncFunction = (async () => {}).constructor
const script = new AsyncFunction('agent', 'pipeline', 'parallel', 'phase', 'log', 'args', 'budget', src.replace('export const meta', 'const meta'))
const pipeline = (items, ...stages) =>
  Promise.all(items.map(async (item, i) => {
    let value = item
    for (const stage of stages) { try { value = await stage(value, item, i) } catch { return null } }
    return value
  }))
const finding = (title) => ({ title, severity: 'high', where: 'a:1', command: 'c', output: 'o', expected: 'e' })
async function go(agent, args = { target: 'diff', intent: 'works' }) {
  const logs = [], calls = []
  const spy = async (prompt, opts) => { calls.push({ prompt, opts }); return agent(prompt, opts) }
  const result = await script(spy, pipeline, null, () => {}, (m) => logs.push(m), args, { total: null })
  return { result, logs, calls }
}
let n = 0
const test = async (name, fn) => { try { await fn(); n++ } catch (e) { console.log(`FAIL ${name}: ${e.message}`); process.exitCode = 1 } }

await test('sorts findings by verdict; a missing verdict is unverified', async () => {
  const { result } = await go((p, o) => o.phase === 'Find'
    ? { tried: 't', findings: o.label === 'find:correctness' ? [finding('A'), finding('B'), finding('C')] : [] }
    : { verdicts: [{ index: 0, reproduced: true, evidence: 'x' }, { index: 1, reproduced: false, evidence: 'y' }] })
  assert.deepEqual(result.confirmed.map((f) => f.title), ['A'])
  assert.deepEqual(result.refuted.map((f) => f.title), ['B'])
  assert.deepEqual(result.unverified.map((f) => f.title), ['C'])
  assert.equal(result.complete, false)
})
await test('no findings: no verifier runs and the review is complete', async () => {
  const { result, calls } = await go(() => ({ tried: 't', findings: [] }))
  assert.equal(calls.length, 3); assert.equal(result.complete, true); assert.equal(result.tried.length, 3)
})
await test('a lost reviewer is named, not hidden', async () => {
  const { result, logs } = await go((p, o) => (o.label === 'find:checks' ? null : { tried: 't', findings: [] }))
  assert.deepEqual(result.missing, ['checks']); assert.equal(result.complete, false)
  assert.ok(logs.some((l) => l.includes('checks')))
})
await test('a lost verifier leaves the findings unverified', async () => {
  const { result } = await go((p, o) => (o.phase === 'Find' ? { tried: 't', findings: [finding('A')] } : null))
  assert.equal(result.unverified.length, 3); assert.equal(result.confirmed.length, 0)
})
await test('own lenses and required args', async () => {
  const { calls } = await go(() => ({ tried: 't', findings: [] }), { target: 'x', intent: 'y', lenses: ['speed'] })
  assert.equal(calls.length, 1); assert.ok(calls[0].prompt.includes('speed'))
  await assert.rejects(go(() => null, { target: 'x' }), /intent/)
})
console.log(`cases=${n}`)
JS
run node "$WORK/drive.mjs" "$PLUGIN/workflows/review-panel.js"
is_rc "workflow" 0; has "all cases ran" "$OUT" "cases=5"
[ "$FAILS" -eq 0 ] || echo "$OUT$ERR"
finish
