// Contract of slap.parse for the todo example (examples/todo).
//
// Each step appends one argument. Every prefix is a complete argument list, so
// `out` is the result slap.parse must return for `args`. The replay runner
// tests/slap_model calls the real parser with the same arguments.
module slap_parse {
  type Action = Init | Arg(str)

  // kind is "add", "done", "help" or "error". Unused fields stay empty.
  type Outcome = {
    kind: str, title: str, priority: str, tags: List[str], id: int,
  }
  // stop is "help" or "error" once the arguments so far fix the result.
  type Scan = {
    cmd: str, wants: str, stop: str,
    title: str, priority: str, tags: List[str], id: str,
  }

  pure val MAX_ARGS = 8
  pure val PRIORITIES = Set("Low", "Normal", "High")
  pure val TOKENS = Set(
    "add", "done", "bogus", "--help", "-h", "--priority", "--priority=Low",
    "--priority=Bad", "High", "--tag", "--tag=x", "--bogus", "--", "milk", "7"
  )
  pure val START: Scan = {
    cmd: "", wants: "", stop: "", title: "", priority: "", tags: [], id: "",
  }
  pure val EMPTY: Outcome = { kind: "", title: "", priority: "", tags: [], id: 0 }

  pure def reject(s: Scan): Scan = { ...s, stop: "error" }

  pure def choose_command(s: Scan, t: str): Scan =
    if (t.in(Set("add", "done"))) { ...s, cmd: t }
    else if (t.in(Set("--help", "-h"))) { ...s, stop: "help" }
    else reject(s)

  pure def set_priority(s: Scan, t: str): Scan =
    if (t.in(PRIORITIES)) { ...s, priority: t, wants: "" }
    else reject(s)

  pure def positional(s: Scan, t: str): Scan =
    if (s.cmd == "add" and s.title == "") { ...s, title: t }
    else if (s.cmd == "done" and s.id == "" and t == "7") { ...s, id: t }
    else reject(s)

  pure def option(s: Scan, t: str): Scan =
    if (t.in(Set("--help", "-h"))) { ...s, stop: "help" }
    else if (s.cmd != "add") reject(s)
    else if (t == "--priority") { ...s, wants: "priority" }
    else if (t == "--priority=Low") set_priority(s, "Low")
    else if (t == "--tag") { ...s, wants: "tag" }
    else if (t == "--tag=x") { ...s, tags: s.tags.append("x") }
    else reject(s)

  pure def read(s: Scan, t: str): Scan =
    if (s.stop != "") s
    else if (s.cmd == "") choose_command(s, t)
    else if (s.wants == "priority") set_priority(s, t)
    else if (s.wants == "tag") { ...s, tags: s.tags.append(t), wants: "" }
    else if (t.in(Set("add", "done", "bogus", "High", "milk", "7"))) positional(s, t)
    else option(s, t)

  pure def finish(s: Scan): Outcome =
    if (s.stop != "") { ...EMPTY, kind: s.stop }
    else if (s.wants != "") { ...EMPTY, kind: "error" }
    else if (s.cmd == "add" and s.title != "") {
      kind: "add", title: s.title,
      priority: if (s.priority == "") "Normal" else s.priority,
      tags: s.tags, id: 0,
    }
    else if (s.cmd == "done" and s.id != "") { ...EMPTY, kind: "done", id: 7 }
    else { ...EMPTY, kind: "error" }

  var scan: Scan
  var args: List[str]
  var out: Outcome
  var last: Action

  action init = all {
    scan' = START,
    args' = [],
    out' = finish(START),
    last' = Init,
  }

  action give(t: str): bool = all {
    args.length() < MAX_ARGS,
    scan' = read(scan, t),
    args' = args.append(t),
    out' = finish(read(scan, t)),
    last' = Arg(t),
  }

  // Random runs pick a real command first more often than the other tokens.
  action step = {
    nondet t = TOKENS.oneOf()
    if (args.length() == 0) any { give("add"), give("done"), give(t) } else give(t)
  }

  // Exhaustive checking covers every argument list up to this length.
  action short_step = all { args.length() < 4, step }

  // The invariants read only the arguments and the result, never `scan`.
  val succeeded = out.kind.in(Set("add", "done"))
  def has(t: str): bool = args.indices().exists(i => args[i] == t)

  // I1: a result has the type named by the first argument.
  val named_variant = succeeded implies (args.length() > 0 and args[0] == out.kind)

  // I2: an argument beats the default, the last one wins, and only an argument
  // changes the value. `--tag` could take a priority token as its own value.
  def last_priority(i: int): bool =
    args.indices().forall(j => j > i implies not(args[j].in(Set("--priority", "--priority=Low"))))
  val argument_wins = out.kind == "add" implies and {
    not(has("--tag")) implies args.indices().forall(i => last_priority(i) implies and {
      args[i] == "--priority=Low" implies out.priority == "Low",
      args[i] == "--priority" implies (i + 1 < args.length() and args[i + 1] == out.priority),
    }),
    not(has("--priority=Low") or has("--priority")) implies out.priority == "Normal",
    out.priority.in(PRIORITIES),
  }

  // I3: help and errors return an empty value.
  val empty_on_failure = not(succeeded) implies
    (out.kind.in(Set("help", "error")) and out == { ...EMPTY, kind: out.kind })

  // I5: help right after the command wins, whatever is missing or follows.
  val help_wins = and {
    (args.length() > 0 and args[0].in(Set("--help", "-h"))) implies out.kind == "help",
    (args.length() > 1 and args[0].in(Set("add", "done")) and args[1].in(Set("--help", "-h")))
      implies out.kind == "help",
  }

  // A result never lacks a required value.
  val required_present = and {
    out.kind == "add" implies (out.title != "" and has(out.title)),
    out.kind == "done" implies (out.id == 7 and has("7")),
  }

  val safe = and {
    named_variant, argument_wins, empty_on_failure, help_wins, required_present,
  }

  // Witnesses: each must be violated, which shows that the case is reachable.
  val never_default = not(out.kind == "add" and out.priority == "Normal")
  val never_override = not(out.kind == "add" and out.priority == "High")
  val never_done = out.kind != "done"
  val never_help_after_title = not(out.kind == "help" and has("milk") and args[0] == "add")
  val never_dashed_tag = not(out.tags.indices().exists(i => out.tags[i] == "--help"))
}
