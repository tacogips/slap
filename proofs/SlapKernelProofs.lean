/-
  Contracts of the pure decisions in slap/kernel, proved over the definitions
  that raven-ir extracts from the Odin source. They hold for every value of the
  parameter types that satisfies the stated preconditions.
-/
import proofs.extracted.SlapKernel
namespace SlapKernel

/-! ## Flag names -/

/-- A flag name never contains an underscore. -/
theorem flag_byte_no_underscore (b : UInt8) : Kernel.flag_byte b ≠ 95 := by
  by_cases h : b = 95 <;> simp [Kernel.flag_byte, Id.run, pure, h]

/-- Only the underscore changes, and it becomes a hyphen. -/
theorem flag_byte_spec (b : UInt8) :
    (b = 95 → Kernel.flag_byte b = 45) ∧ (b ≠ 95 → Kernel.flag_byte b = b) := by
  by_cases h : b = 95 <;> simp [Kernel.flag_byte, Id.run, pure, h]

/-! ## Argument scan -/

/-- The remaining length is exact: neither subtraction wraps. -/
theorem remaining_toInt (index length : Int64)
    (h0 : 0 ≤ index.toInt) (h1 : index.toInt < length.toInt) :
    (length - index - 1).toInt = length.toInt - index.toInt - 1 := by
  have hl := Int64.toInt_lt length
  have e1 : (length - index).toInt = length.toInt - index.toInt := by
    rw [Int64.toInt_sub, Int.bmod_def]; split <;> omega
  have one : (1 : Int64).toInt = 1 := by decide
  rw [Int64.toInt_sub, e1, one, Int.bmod_def]
  split <;> omega

/-- The count is the mathematical minimum, even when `wanted` is the maximum integer. -/
theorem values_present_toInt (index wanted length : Int64)
    (h0 : 0 ≤ index.toInt) (h1 : index.toInt < length.toInt) :
    (Kernel.values_present index wanted length).toInt =
      min wanted.toInt (length.toInt - index.toInt - 1) := by
  have hr := remaining_toInt index length h0 h1
  simp only [Kernel.values_present, Kernel.raven_min, Id.run, pure]
  split
  · rename_i h
    have := Int64.le_iff_toInt_le.1 h
    omega
  · rename_i h
    have : ¬ (wanted.toInt ≤ (length - index - 1).toInt) := fun x => h (Int64.le_iff_toInt_le.2 x)
    omega

/-- The values lie inside the argument list, so the slice after `index` is in
bounds and the scan moves forward and ends. It stops short only at the end. -/
theorem values_present_in_bounds (index wanted length : Int64)
    (h0 : 0 ≤ index.toInt) (h1 : index.toInt < length.toInt) (hw : 0 ≤ wanted.toInt) :
    let next := index.toInt + 1 + (Kernel.values_present index wanted length).toInt
    index.toInt < next ∧ next ≤ length.toInt ∧
      ((Kernel.values_present index wanted length).toInt = wanted.toInt ∨ next = length.toInt) := by
  have h := values_present_toInt index wanted length h0 h1
  simp only [h]
  omega

/-! ## Required ranges -/

/-- `n` items satisfy a range whose maximum is exclusive. The largest integer means no maximum. -/
def Admits (minimum maximum : Int64) (n : Int) : Prop :=
  minimum.toInt ≤ n ∧ (maximum.toInt = 2^63 - 1 ∨ n < maximum.toInt)

/-- A range is accepted exactly when it admits some non-empty list and rejects some length. -/
theorem range_ok_spec (minimum maximum : Int64)
    (h0 : 0 ≤ minimum.toInt) (h1 : 0 ≤ maximum.toInt) (h2 : minimum.toInt < 2^63 - 1) :
    Kernel.range_ok minimum maximum = true ↔
      (∃ n : Int, 1 ≤ n ∧ Admits minimum maximum n) ∧ (∃ n : Int, 0 ≤ n ∧ ¬ Admits minimum maximum n) := by
  have two : (2 : Int64).toInt = 2 := by decide
  have zero : (0 : Int64).toInt = 0 := by decide
  have top : (9223372036854775807 : Int64).toInt = 9223372036854775807 := by decide
  have hm := Int64.toInt_lt maximum
  have key : Kernel.range_ok minimum maximum = true ↔
      minimum.toInt < maximum.toInt ∧ 2 ≤ maximum.toInt ∧
        ¬ (minimum.toInt = 0 ∧ maximum.toInt = 9223372036854775807) := by
    simp only [Kernel.range_ok, Id.run, pure, Bool.and_eq_true, Bool.not_eq_true', decide_eq_true_eq,
      Bool.and_eq_false_iff, decide_eq_false_iff_not, ge_iff_le, Int64.lt_iff_toInt_lt,
      Int64.le_iff_toInt_le, ← Int64.toInt_inj, two, zero, top]
    omega
  rw [key]
  unfold Admits
  constructor
  · rintro ⟨a, b, c⟩
    refine ⟨⟨max 1 minimum.toInt, by omega, by omega, by omega⟩, ?_⟩
    by_cases hz : minimum.toInt = 0
    · exact ⟨maximum.toInt, by omega, by omega⟩
    · exact ⟨0, by omega, by omega⟩
  · rintro ⟨⟨n, hn, a, b⟩, ⟨m, hm0, c⟩⟩
    refine ⟨by omega, by omega, by omega⟩

end SlapKernel
