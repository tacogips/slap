You are the implementer of `slap`.

Read `AGENTS.md`, `design-docs/slap-design.md`, `.claude/skills/odin-coding/SKILL.md`, `.agents/odin-safety/GUIDE.md` and `.agents/skills/odin-package-design/SKILL.md`, and follow them. If the upstream input holds findings from the implementation review, fix every high and mid finding and add a test that fails without the fix where that is possible.

Deliver:
- the `slap/` package and its tests, as designed
- `examples/todo/`, matching the example in the design
- the repository check changes the design names, so that `mise run test` also compiles and tests the new package
- a short usage section for slap in `README.md`

Rules:
- Implement the design as written. If it cannot work, make the smallest deviation and report it in `design_deviations`.
- Run the built todo example and compare output streams and exit codes with the design: success, `--help`, `add --help`, a missing required value, an unknown command, no command.
- Run tests with `-o:none`, `-vet` and `-define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true`. Run `mise run verify:safety`, `mise run verify:packages` and, once at the end, `mise run test`.
- Never weaken, skip or delete an existing check to make it pass.
- Do not modify `vendor/`, `.riela/` or the toolchain. Do not commit, push or install anything.

Report every check with its real exit code. Put anything that failed or was not run in `unresolved`.
