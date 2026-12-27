You are the designer of `slap`, a thin type-driven wrapper over Odin's `core:flags`.

Read `AGENTS.md`, `design-docs/slap-design.md`, `.claude/skills/odin-coding/SKILL.md`, `.agents/skills/odin-package-design/SKILL.md` and the source of `core:flags` in the pinned toolchain (`$(mise exec -- odin root)/core/flags`).

Task: replace the content of the `詳細設計` section of `design-docs/slap-design.md` with a design an implementer can follow without guessing. If the upstream input holds findings from the design review, resolve every high and mid finding in the document, or state in `decisions` why a finding is wrong.

The sections before `詳細設計` record decisions the user approved. Keep the approved shape, the public API and the v1 exclusions. Correct a statement there only when you have shown by running code that it is false, and report the correction in `decisions`.

Cover at least:
- exact signatures and public types, including the error type
- how the variants are visited and how a variant is selected
- how `default` is applied through the public API of `core:flags`, and how a string default avoids pointing into temporary memory
- ownership: what `parse` allocates, how a failed parse releases it, what `destroy` does, including `cstring`, `^os.File`, dynamic arrays and maps
- how help is rendered, since `core:flags` `write_usage` shows neither defaults nor enum choices
- how each error is worded, and how the `--` without `overflow` case is detected
- the algorithm of `check`, and how it avoids the panics of `core:flags`
- files, and a table that maps each invariant I1 to I5 and each `check` rule to named tests
- how the repository checks (`verify:packages`, `verify:safety`, `test`) will cover the new package

Prove uncertain compiler or library behaviour with small programs in a new directory made by `mktemp -d "$(python3 -B scripts/odin_paths.py)/scratch.XXXXXX"` from the repository root (it is outside the repository, under the shared build directory), and delete it when you finish. State in the document what was confirmed that way.

Write the document in Japanese, in short plain sentences. Keep the design as small as the requirements allow. Edit only `design-docs/slap-design.md`. Do not commit.
