# slap

Type-driven command-line argument parser for Odin, built as a small layer over
`core:flags`. A struct is a command, a union of structs is a set of
subcommands, and you dispatch with an exhaustive `switch`. See
[Using slap](#using-slap).

## Development

The repository uses macOS with Xcode command line tools and mise. Run from the
project root. Review the configuration before trusting it.

```text
mise trust
mise install
mise run raven:checkout
mise run build:cli
mise exec -- raven veil install --check
mise run test
```

On a newly generated project, `mise run raven:checkout` registers and fetches
the pinned `tacogips/raven` submodule at `vendor/raven`. Commit `.gitmodules`
and the `vendor/raven` gitlink with your project. Subsequent clones can use
`git submodule update --init`. The build task also initializes the submodule.

Model checks use the shared Veil installation for Quint 0.35.0. Use
`mise run verify` for model checking, Rust simulation, replay and native proof
integration. `mise run test` also checks failure handling. The native Raven
commands under ignored `bin/` are on the mise PATH. Prefix commands with
`mise exec --` outside an activated shell.

## Using slap

Define one Odin struct for a single-command CLI, or a union of structs for
subcommands. Put an unnamed `slap.Cmd` field with a `cmd` tag first in each union
variant. Describe arguments with `args` and `usage` tags, and set optional
defaults with `default`. Call `slap.parse_or_exit(Command, os.args)` in
`main` and switch on the returned command type. Add a test that expects
`slap.check(Command)` to return an empty string.

```sh
mise run odin build examples/todo -o:none
mise run odin -- run examples/todo -o:none -- add --help
mise run odin -- run examples/todo -o:none -- add "Pick up milk" --priority High --tag errands
```

For library use, pass `os.args[1:]` to `slap.parse` and handle the returned
error yourself. Keep the input strings alive while using the parsed value,
and call `slap.destroy` with the parse allocator to release owned fields.
See the [todo example](examples/todo/main.odin) for a complete CLI.

To use slap in your project, copy the `slap/` directory, including
`slap/kernel`, and import it. It depends only on Odin's `base:` and `core:`
libraries and is tested with Odin `dev-2026-12`.

`mise run verify:slap` proves the argument scan bounds and range rules in Lean,
checks every argument list up to length four with Veil, checks five
reachability witnesses, and replays 1,000 Quint traces on the real parser.
The model covers the todo commands and 15 argument values. It does not
cover `core:flags` internals, value conversion, files or allocation failures;
the regular tests exercise those.

slap is available under the [MIT License](LICENSE).

## Build output

`mise run build:cli` and tasks that depend on it prepare two local links.
`.raven` points to `~/.builds/raven/<directory>-<hash>/` and
`_apalache-out` points to its `_apalache-out` subdirectory. The hash is
the first 16 hex digits of SHA-256 of the canonical checkout path. Same-name
clones and worktrees have distinct paths. Switching branches in place
reuses the same directory. Set `RAVEN_BUILD_ROOT` before the first run to
choose another parent. The CLI binaries stay in ignored `bin/`.

Set the user policy in `~/.config/raven/config.toml` or, if set,
`$XDG_CONFIG_HOME/raven/config.toml`. For example,

```toml
[build]
build-dir = "~/.builds/raven/{workspace-name}-{workspace-path-hash}"
```

A plain absolute parent directory also works. Raven adds the checkout
name and path hash automatically. Custom leaf patterns must include
`{workspace-path-hash}`. The environment override `RAVEN_BUILD_ROOT`
takes precedence. Run `raven home` at the checkout root for the active output
directory. It follows the existing `.raven` link or uses the existing local
directory. Before setup it reports the configured destination without writing.
A dangling link or file fails the lookup. Before changing HOME, follow the guarded preparation sequence in
[AGENTS.md](AGENTS.md#temporary-files).
Use `raven builds path` to inspect the configured migration destination,
`raven builds prepare` to create links and `raven builds migrate` to move
existing outputs while idle. Mise invokes these commands through the native
CLI.

With an explicit build directory, a local output directory or a mismatched
link stops preparation before any verification command writes to it. Use
`raven home` and `raven builds path` to inspect the active and configured
directories. When no build policy is set, existing usable checkouts keep
their active location. Stop writers before `mise run builds:migrate`.
Migration refuses to merge existing output trees.

For disposable test binaries use `raven builds run -- PROGRAM [ARG...]`.
The child writes to `RAVEN_RUN_DIR`. Success removes that private directory.
Failures keep it for inspection. Set `RAVEN_KEEP_TEST_SCRATCH=1` to retain a
successful run. A successful `raven quint test` reclaims its verified traces
unless `RAVEN_QUINT_KEEP_ALL=1` is set. To check the same traces twice,
append `--after-replay PROGRAM [ARG...]` to the test command. The program
receives `RAVEN_TRACE_DIR` and must succeed before cleanup. See `raven skill`
for more examples.

The Lean-specific `RAVEN_LEAN_OUT` and `RAVEN_LEAN_OLEAN` settings
still override their respective defaults.

## Odin build output

Use the `odin` mise task for standalone Odin packages. It sends executables,
test binaries, and libraries to `~/.builds/odin/<package>-<path-hash>/`. The hash
uses the first 12 hexadecimal digits of SHA-256 of the resolved absolute
package path. Separate checkouts and same-named packages get separate
directories. Set `ODIN_BUILD_ROOT` to use another root.

Each invocation creates a private `run-*` directory directly under that
hashed directory for `TMPDIR`, `TMP` and `TEMP`. It is removed when the
command returns, including on compiler failure. To locate the checkout's
hashed directory before changing HOME, run `python3 -B scripts/odin_paths.py`.

`python3 -B scripts/odin_paths.py --logical` prints the same directory (same
device and inode) spelled through the configured root, such as
`ODIN_BUILD_ROOT` or `~/.builds/odin`, without resolving symlink aliases or
collapsing `..`. A relative root is anchored at the current directory. Other
flags are rejected, and the command fails if the spelling does not reach the
directory. Capture it after the Raven preflight in AGENTS.md and before
changing HOME, then pass it as one quoted argument to a foreground subprocess
of the existing background runner. Keep the runner's cleanup rules:

```sh
logical=$(python3 -B scripts/odin_paths.py --logical) || exit $?
HOME="$private_home" some-command "$logical" || exit $?
```

```text
mise run odin build replay
mise run odin test path/to/package
mise run odin build path/to/library -build-mode:static
mise run odin build path/to/library -build-mode:shared
```

Use `mise run odin run path/to/package` to run a program, or
`mise run odin -- run path/to/package -- arg1` to pass it an argument.
Odin removes executables from `run` and `test` after they finish unless you pass
`-keep-executable`. Raven verification uses `.raven/` for its integration
outputs and traces.

## From Odin to Quint and Lean

Start with a pure Odin package or an explicit state transition. Use the
compiler check and inspect the reported arithmetic obligations.

```text
raven-ir check examples/gate_controller
raven-ir obligations examples/gate_controller
raven-ir extract-quint examples/gate_controller -o .raven/gate.qnt
raven-quint check .raven/gate.qnt
raven-ir extract-lean examples/gate_controller -o .raven/Gate.lean
raven-lean olean .raven/Gate.lean
```

The extraction is restricted to the supported verification fragment. Keep
independent Quint invariants and Lean proofs in separate files. Use
`raven-ir check-quint SOURCE OUTPUT` and `raven-ir check-lean SOURCE OUTPUT`
to detect stale generated models. Typechecking generated definitions alone
does not establish a property of your implementation.

### Checked array updates

The advanced fragment supports fixed arrays, slices, concrete generic
instances and restricted mutable borrows. Try the grid example with
checked indexing and arithmetic.

```text
raven-ir check --fragment=advanced examples/fixed_arrays
raven-ir extract-quint --fragment=advanced examples/fixed_arrays -o .raven/grid.qnt
raven-quint check .raven/grid.qnt
raven-ir extract-lean --fragment=advanced examples/fixed_arrays -o .raven/Grid.lean
raven-lean olean .raven/Grid.lean
```

Quint requires finite bounds for loops and recursion. Check
`raven-ir bounds --fragment=advanced PACKAGE` and supply
`--quint-bound PROC=K` where needed. Treat a bound failure as a distinct
outcome and prove the bound separately if the application requires it.

## Quint to Odin

```text
raven-quint check specs/counter.qnt
raven quint verify specs/counter.qnt --invariant safe
raven-quint simulate specs/counter.qnt safe 10 30 42
raven-quint test specs/counter.qnt safe 10 30 42
```

The last three arguments select trace count, step bound and seed. Each run
prints a fresh directory. Use `raven-quint replay PATH.itf.json` to repeat a
trace or `raven-quint shrink PATH.itf.json NEW.itf.json` to save the shortest
failing prefix of a deterministic step mismatch. The original stays intact.

The counter saturates at ten and resets to zero. In replay/main.odin, register
callbacks in a quint-odin Model parameterized by your state type. The selector
names a string field of each ITF state. The first operation must be init.
Callbacks consume inputs from the current row. The comparator checks the
independently computed state on every row. Use q.integer for signed 64-bit
integers including ITF #bigint. Other values are raw Odin JSON unions.
Set `RAVEN_RUNNER` to select another runner package. Veil checks every
reachable state. Replay checks the sampled executions of the implementation.

## Lean to Odin

```text
raven-lean prove proofs/Verified.lean
raven-lean bindings
raven-lean build
raven-lean run
```

The example proves an upper bound and preservation below the limit for UInt32
clamp. Odin calls the compiled function after Lean initialization. The ABI
generator accepts raven_ exports with supported fixed-width scalar C types.
Review generated lean-odin/lean.odin when signatures change. Build rejects
stale bindings. Use relative alphanumeric module paths and a single standalone
Lean module. The local executable uses the project library and pinned Lean
runtime. Rebuild after moving the checkout. The proof covers the Lean function.
The host, compiler, FFI and memory management remain trusted.

Use `raven quint` and `raven lean` as aliases, or `raven verify` to run both.
