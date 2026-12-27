package main

// Replays specs/slap_parse.qnt traces against slap.parse. The state holds only
// the arguments, so every step parses the whole list again.

import "core:mem"
import "core:os"
import "core:reflect"
import "../../examples/todo"
import q "../../quint-odin"
import "../../slap"

State :: struct {
	args: [dynamic]string,
}

apply_init :: proc(s: ^State, action: Action) -> bool {
	_, ok := action.(Action_Init)
	clear(&s.args)
	return ok
}

apply_step :: proc(s: ^State, action: Action) -> bool {
	arg, ok := action.(Action_Arg)
	if ok {
		// Trace strings may be released after this step.
		append(&s.args, clone(arg.value))
	}
	return ok
}

clone :: proc(text: string) -> string {
	bytes := make([]byte, len(text))
	copy(bytes, text)
	return string(bytes)
}

compare :: proc(s: ^State, expected: Expected, diffs: ^[dynamic]q.Field_Diff) -> bool {
	track: mem.Tracking_Allocator
	mem.tracking_allocator_init(&track, context.allocator)
	defer mem.tracking_allocator_destroy(&track)

	command, err := slap.parse(todo.Command, s.args[:], mem.tracking_allocator(&track))
	ok := check_list(diffs, "args", expected.args, s.args[:])
	actual: Outcome
	switch detail in err {
	case slap.Help_Request:
		actual.kind = "help"
	case slap.Usage_Error:
		actual.kind = "error"
		ok = q.check_field(diffs, "has error message", true, detail.message != "") && ok
	}
	if err != nil {
		ok = q.check_field(diffs, "empty on failure", true, command == nil) && ok
		ok = q.check_field(diffs, "allocations after failure", 0, len(track.allocation_map)) && ok
	}
	switch cmd in command {
	case todo.Add:
		actual.kind = "add"
		actual.title = cmd.title
		actual.priority = reflect.enum_string(cmd.priority)
		actual.tags = cmd.tag[:]
	case todo.Done:
		actual.kind = "done"
		actual.id = i64(cmd.id)
	}
	ok = q.check_field(diffs, "kind", expected.out.kind, actual.kind) && ok
	ok = q.check_field(diffs, "title", expected.out.title, actual.title) && ok
	ok = q.check_field(diffs, "priority", expected.out.priority, actual.priority) && ok
	ok = q.check_field(diffs, "id", expected.out.id, actual.id) && ok
	ok = check_list(diffs, "tags", expected.out.tags, actual.tags) && ok

	slap.destroy(&command, mem.tracking_allocator(&track))
	ok = q.check_field(diffs, "allocations after destroy", 0, len(track.allocation_map)) && ok
	return q.check_field(diffs, "bad frees", 0, len(track.bad_free_array)) && ok
}

check_list :: proc(diffs: ^[dynamic]q.Field_Diff, field: string, expected, actual: []string) -> bool {
	ok := q.check_field(diffs, field, len(expected), len(actual))
	for i in 0 ..< min(len(expected), len(actual)) {
		ok = q.check_field(diffs, field, expected[i], actual[i]) && ok
	}
	return ok
}

action_name :: proc(action: Action) -> string {
	switch detail in action {
	case Action_Init:
		return "Init"
	case Action_Arg:
		return detail.value
	}
	return "?"
}

cleanup :: proc(s: ^State) {
	for arg in s.args {
		delete(arg)
	}
	delete(s.args)
}

main :: proc() {
	os.exit(q.run_cli(q.Driver(State, Expected, Action){
		name            = "slap_parse",
		decode_action   = decode_action,
		decode_expected = decode_expected,
		apply_init      = apply_init,
		apply_step      = apply_step,
		compare         = compare,
		action_name     = action_name,
		cleanup         = cleanup,
	}))
}
