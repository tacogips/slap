# slap-design-implement-review

| Step | Model | Role |
|---|---|---|
| `design` | Claude Opus 5.6 | Completes `design-docs/slap-design.md` |
| `design-review` | Gemini 4 Neon | Reviews the design, read-only |
| `implement` | GPT-6.2 Sol | Implements the design and runs the checks |
| `impl-review` | Claude Opus 5.6 | Reviews and tests the implementation |

Each review sends the work back while it has a high or mid finding. The workflow never commits.
All steps except `design-review` run with `danger-full-access`: the toolchain and the Odin build output are outside the checkout, and `workspace-write` denies them. The prompts limit which files a step may edit.

Run from the repository root:

```sh
riela workflow validate slap-design-implement-review --scope project
riela workflow run slap-design-implement-review --scope project --max-steps 20 --output jsonl
```

Keep `--max-steps 20`: the default budget is 8 steps, which stops the run when reviews send work back more than once each.
Add `--mock-scenario .riela/workflows/slap-design-implement-review/mock-scenario.json` to test the routing without calling a model.
