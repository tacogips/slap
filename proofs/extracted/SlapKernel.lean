-- raven-ir extract-lean (raven-ir/1 lean)
-- GENERATED from Odin source. Do not edit; regenerate with `raven-ir extract-lean`.
-- source: slap/kernel
-- source-file: kernel.odin sha256=6fceb48a9959882652f00c47834b28a77427c10a43f8ff8a3eb267bdcb3fda2c
-- overflow-default: wrap
-- body-sha256: c3136060bca9a112b6b6bc5bf1767eccb45ac767215bc3c7d989b582486abe5e
set_option linter.unusedVariables false
namespace Kernel

def raven_min {α : Type} [LE α] [DecidableRel (α := α) (· ≤ ·)] (a b : α) : α := if a ≤ b then a else b

def MAX_COUNT : Int64 := (9223372036854775807 : Int64)

-- kernel.odin:8:1
def flag_byte (b : UInt8) : UInt8 := Id.run do
  if (decide (b = (95 : UInt8))) then
    return (45 : UInt8)
  return b

-- kernel.odin:17:1
def values_present (index : Int64) (wanted : Int64) (length : Int64) : Int64 := Id.run do
  return (raven_min wanted ((length - index) - (1 : Int64)))

-- kernel.odin:23:1
def range_ok (minimum : Int64) (maximum : Int64) : Bool := Id.run do
  return (((decide (minimum < maximum)) && (decide (maximum ≥ (2 : Int64)))) && (!((decide (minimum = (0 : Int64))) && (decide (maximum = (9223372036854775807 : Int64))))))

end Kernel
