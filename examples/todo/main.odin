package todo

import "../../slap"
import "core:fmt"
import "core:os"

Priority :: enum { Low, Normal, High }

Add :: struct {
	_:        slap.Cmd        `cmd:"add" args:"hidden" usage:"Add a task."`,
	title:    string          `args:"pos=0,required" usage:"Task title."`,
	priority: Priority        `default:"Normal" usage:"Task priority."`,
	tag:      [dynamic]string `usage:"Tag to attach. Repeatable."`,
}

Done :: struct {
	_:  slap.Cmd `cmd:"done" args:"hidden" usage:"Mark a task as done."`,
	id: int      `args:"pos=0,required" usage:"Task id."`,
}

Command :: union { Add, Done }

main :: proc() {
	command := slap.parse_or_exit(Command, os.args)
	defer slap.destroy(&command)
	switch cmd in command {
	case Add:
		run_add(cmd)
	case Done:
		run_done(cmd)
	}
}

run_add :: proc(cmd: Add) {
	fmt.printfln("Added %q (priority: %v).", cmd.title, cmd.priority)
	for tag in cmd.tag {
		fmt.printfln("  Tag: %s", tag)
	}
}

run_done :: proc(cmd: Done) {
	fmt.printfln("Marked task %d as done.", cmd.id)
}
