"""Verify the built todo CLI's stdout, stderr, and exit status."""

from pathlib import Path
import shlex
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from odin_paths import build_dir

COMMAND_LIST = (
    b"Usage: todo <command> [flags]\n\n"
    b"Commands:\n"
    b"  add   Add a task.\n"
    b"  done  Mark a task as done.\n\n"
    b"Run `todo <command> --help` for the flags of a command.\n"
)
ADD_HELP = (
    b"Usage: todo add <title> [flags]\n\n"
    b"Add a task.\n\n"
    b"Flags:\n"
    b"  <title>, --title <string>  Task title. (required)\n"
    b"  --priority <Priority>      Task priority. (default: Normal; one of: Low, Normal, High)\n"
    b"  --tag <string>             Tag to attach. Repeatable. (repeatable)\n"
    b"  -h, --help                 Show this help.\n"
)
CASES = (
    (("add", "Pick up milk", "--tag", "errands", "--tag=food"),
     0, b'Added "Pick up milk" (priority: Normal).\n  Tag: errands\n  Tag: food\n', b""),
    (("done", "42"), 0, b"Marked task 42 as done.\n", b""),
    (("--help",), 0, COMMAND_LIST, b""),
    (("add", "--help"), 0, ADD_HELP, b""),
    (("add",), 2, b"", b"error: The required flag `title` was not set.\nhint: run `todo add --help`\n"),
    (("delete",), 2, b"", b"error: Unknown command `delete`.\nhint: run `todo --help`\n"),
    ((), 2, b"", b"error: No command was given.\nhint: run `todo --help`\n"),
)


def main():
    binary = build_dir(ROOT / "examples" / "todo") / "todo"
    failed = False
    for args, status, stdout, stderr in CASES:
        result = subprocess.run([binary, *args], capture_output=True, timeout=10)
        expected = (status, stdout, stderr)
        actual = (result.returncode, result.stdout, result.stderr)
        if actual != expected:
            failed = True
            print(f"{shlex.join(('todo', *args))}: expected {expected!r}, got {actual!r}")
        else:
            print(f"{shlex.join(('todo', *args))}: exit {result.returncode}, stdout and stderr matched")
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
