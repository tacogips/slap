#+test
package todo

import "../../slap"
import "core:testing"

@(test)
command_schema_is_valid :: proc(t: ^testing.T) {
	testing.expect_value(t, slap.check(Command), "")
}
