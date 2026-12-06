# supabase-stripe-preflight

A free, read-only pre-launch checklist your coding agent runs on a Next.js + Supabase + Stripe app. Seven items, the mistakes that most often look finished in AI-written code:

| ID | Item |
|---|---|
| R1 | Every table in `public` has row level security on |
| R2 | No policy lets anyone write, or read user data |
| R3 | Rows that belong to someone are scoped to them |
| W1 | The Stripe webhook checks the signature on the raw body |
| W2 | A repeated event cannot grant twice, and a failure makes Stripe retry |
| S1 | No secret key can reach the browser |
| S2 | No secret is committed |

The agent prints a table with pass, fail or not checked for each item, with `file:line` evidence, and changes nothing. It then offers to fix the fails one at a time.

## Install

```bash
npx skills add launchsaas/supabase-stripe-preflight
```

Or copy `skills/supabase-stripe-preflight/` into your project's `.claude/skills/` (Claude Code) or `.agents/skills/` (other agents that read Agent Skills).

Then ask your agent: "run the supabase-stripe-preflight skill", or "is my app safe to launch?"

## What it is not

A checklist, not a security audit. It reads the code in your repo, not your Supabase or Stripe dashboard, and it covers seven items, not everything. A pass means the agent found `file:line` evidence for that item, nothing more. The skill lists what it does not cover at the end of its run.

Tested with Claude Code. The skill is plain Markdown in the Agent Skills format, so other agents that read skills can run it; we have not tested them.

## How it is tested

`tests/fixture-app` is a small app with one planted mistake per item; `tests/fixture-fixed` is the same app with each one fixed. `tests/run.sh` checks that every planted mistake is still there, that its fix is in the fixed app, and that the skill has an item for it:

```bash
tests/run.sh
```

To check the agent itself, copy each app out of the repo, run `git init && git add -A && git commit -qm app` in the copy, open your agent there and run the skill. `fixture-app` should come back with a fail for each row of `tests/flaws.tsv`; `fixture-fixed` should have no fails; `git status` should be clean after both.

## Where it comes from

The seven items are a free subset of the checks in [LaunchSaaS](https://launchsaas.dev), a library of 20+ tested packages with agent skills for Next.js, Supabase and Stripe apps. Free browser tools: [RLS checker](https://launchsaas.dev/tools/supabase-rls-checker), [Stripe webhook signature tester](https://launchsaas.dev/tools/stripe-webhook-signature).

MIT license.
