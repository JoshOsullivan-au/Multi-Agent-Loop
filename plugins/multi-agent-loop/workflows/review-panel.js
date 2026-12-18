export const meta = {
  name: 'review-panel',
  description: 'Review a change from several angles, then keep only the findings that a second agent reproduces',
  whenToUse: 'A risky change that needs more than one reviewer. Pass args {target, intent, lenses?}.',
  phases: [
    { title: 'Find', detail: 'one reviewer for each angle' },
    { title: 'Prove', detail: 'one verifier for each reviewer reruns its findings' },
  ],
}

const LENSES = [
  { key: 'correctness', ask: 'wrong results, missed edge cases, broken error handling and races' },
  { key: 'regression', ask: 'behaviour that worked before this change and does not work now, in callers too' },
  { key: 'checks', ask: 'tests and done checks that pass when the code is wrong: break the code and see if they notice' },
]

const FINDINGS = {
  type: 'object',
  required: ['findings', 'tried'],
  properties: {
    tried: { type: 'string', description: 'what was run or read, in one or two sentences' },
    findings: {
      type: 'array',
      items: {
        type: 'object',
        required: ['title', 'severity', 'where', 'command', 'output', 'expected'],
        properties: {
          title: { type: 'string' },
          severity: { enum: ['high', 'medium', 'low'] },
          where: { type: 'string', description: 'file:line' },
          command: { type: 'string', description: 'exact command that shows the fault' },
          output: { type: 'string', description: 'what that command printed' },
          expected: { type: 'string', description: 'what the intent requires instead' },
        },
      },
    },
  },
}

const VERDICTS = {
  type: 'object',
  required: ['verdicts'],
  properties: {
    verdicts: {
      type: 'array',
      items: {
        type: 'object',
        required: ['index', 'reproduced', 'evidence'],
        properties: {
          index: { type: 'integer', description: 'the number of the finding, from 0' },
          reproduced: { type: 'boolean' },
          evidence: { type: 'string', description: 'the output of your own run' },
        },
      },
    },
  },
}

const target = args && args.target
const intent = args && args.intent
if (!target || !intent) {
  throw new Error('review-panel needs args {target, intent}: what to review (a diff, branch or path) and what it must do')
}
const lenses = args.lenses
  ? args.lenses.map((ask, i) => ({ key: `lens-${i + 1}`, ask }))
  : LENSES

const COMMON = `Target: ${target}
Intent: ${intent}
Do not change the target. Do anything that writes files in a copy in a new temporary folder or a detached git worktree, and remove it afterwards. Never print a secret.`

const reviewed = await pipeline(
  lenses,
  (lens) =>
    agent(
      `Review this change for one thing: ${lens.ask}.\n${COMMON}\nProve each finding by running a command. Leave out what you cannot prove. An empty list is a valid result.`,
      { label: `find:${lens.key}`, phase: 'Find', model: 'sonnet', effort: 'medium', schema: FINDINGS },
    ),
  (report, lens) => {
    if (!report) return null
    if (!report.findings.length) return { lens: lens.key, tried: report.tried, findings: [] }
    const list = report.findings.map((f, i) => `${i}. ${JSON.stringify(f)}`).join('\n')
    return agent(
      `Another reviewer reported these findings. Rerun each command yourself and decide if the fault is real and goes against the intent. Try to refute each one. Give one verdict for each number.\n${COMMON}\n${list}`,
      { label: `prove:${lens.key}`, phase: 'Prove', model: 'opus', effort: 'high', schema: VERDICTS },
    ).then((reply) => ({
      lens: lens.key,
      tried: report.tried,
      findings: report.findings.map((finding, i) => {
        const verdict = reply && reply.verdicts.find((v) => v.index === i)
        const status = !verdict ? 'unverified' : verdict.reproduced ? 'confirmed' : 'refuted'
        return { ...finding, lens: lens.key, status, evidence: verdict ? verdict.evidence : '' }
      }),
    }))
  },
)

const missing = lenses.filter((_, i) => !reviewed[i]).map((lens) => lens.key)
const all = reviewed.filter(Boolean).flatMap((r) => r.findings)
const pick = (status) => all.filter((f) => f.status === status)
log(`${pick('confirmed').length} confirmed, ${pick('refuted').length} refuted, ${pick('unverified').length} unverified`)
if (missing.length) log(`No result from: ${missing.join(', ')}. Those angles are not reviewed.`)

return {
  complete: missing.length === 0 && pick('unverified').length === 0,
  missing,
  confirmed: pick('confirmed'),
  unverified: pick('unverified'),
  refuted: pick('refuted').map(({ title, where, evidence }) => ({ title, where, evidence })),
  tried: reviewed.filter(Boolean).map(({ lens, tried }) => ({ lens, tried })),
}
