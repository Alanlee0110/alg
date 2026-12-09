/-!
# 使用 AI：Claude（Anthropic Claude Opus 5.5，透過 Claude Code 撰寫）

# Week 13：用 Lean 4 寫數學證明

不需要 Mathlib，只用 Lean 4 內建功能。檢查方式：

    lean Proofs.lean

沒有輸出任何錯誤，就代表下面所有定理都已被 Lean 驗證為正確。

內容：
1. 命題邏輯：肯定前件、三段論、對偶命題、De Morgan 定律、雙重否定
2. 數學歸納法：高斯求和、奇數和等於平方數、week2 遞迴式的封閉公式
3. 奇偶性：偶數 + 偶數、奇數 + 奇數、每個數非奇即偶、連續兩數乘積必為偶數
4. 對角線論證：Cantor 定理（和 week12 停機問題用的是同一招）
-/

namespace Week13

/-! ## 1. 命題邏輯

在 Lean 裡，命題就是型別，證明就是該型別的值：
`p → q` 的證明就是一個「把 p 的證明變成 q 的證明」的函數。 -/

section Logic
variable (p q r : Prop)

/-- 肯定前件（Modus Ponens）：有 p，又有 p → q，就得到 q -/
theorem modus_ponens (hp : p) (hpq : p → q) : q := hpq hp

/-- 三段論：p → q、q → r，則 p → r（就是函數合成） -/
theorem syllogism (hpq : p → q) (hqr : q → r) : p → r :=
  fun hp => hqr (hpq hp)

/-- 對偶命題：p → q 則 ¬q → ¬p -/
theorem contrapositive (hpq : p → q) : ¬q → ¬p :=
  fun hnq hp => hnq (hpq hp)

/-- De Morgan 定律：¬(p ∨ q) ⇔ ¬p ∧ ¬q -/
theorem de_morgan_or : ¬(p ∨ q) ↔ ¬p ∧ ¬q :=
  ⟨fun h => ⟨fun hp => h (Or.inl hp), fun hq => h (Or.inr hq)⟩,
   fun ⟨hnp, hnq⟩ h => h.elim hnp hnq⟩

/-- 雙重否定：¬¬p → p。這條需要古典邏輯（排中律），所以用 Classical -/
theorem double_negation (h : ¬¬p) : p := Classical.byContradiction h

end Logic

/-! ## 2. 數學歸納法

證明「對所有自然數 n 都成立」：先證 n = 0，再證「n 成立 ⇒ n+1 成立」。
`omega` 是 Lean 內建的自動證明器，專門處理整數的加減與「乘上常數」的等式和不等式。 -/

/-- 0 + 1 + 2 + ... + n -/
def sumTo : Nat → Nat
  | 0 => 0
  | n + 1 => sumTo n + (n + 1)

/-- 先讓 Lean 算一個具體例子 -/
example : sumTo 100 = 5050 := rfl

/-- 高斯求和：2 × (1 + 2 + ... + n) = n(n+1) -/
theorem gauss_sum (n : Nat) : 2 * sumTo n = n * (n + 1) := by
  induction n with
  | zero => rfl
  | succ n ih =>
    -- 展開 sumTo 和乘法分配律，剩下的就是線性等式，交給 omega
    simp only [sumTo, Nat.mul_add, Nat.add_mul, Nat.mul_one, Nat.one_mul] at ih ⊢
    omega

/-- 前 n 個奇數的和：1 + 3 + 5 + ... + (2n-1) -/
def sumOdd : Nat → Nat
  | 0 => 0
  | n + 1 => sumOdd n + (2 * n + 1)

/-- 前 n 個奇數的和等於 n² -/
theorem sum_odd_eq_square (n : Nat) : sumOdd n = n * n := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp only [sumOdd, Nat.mul_add, Nat.add_mul, Nat.mul_one, Nat.one_mul]
    omega

/-! ### week2 的遞迴式，這次用證明取代測試

week2 的 recurrence.py 只能拿幾個 n 驗算，這裡證明對「所有」n 都成立。
Lean 的自然數從 0 開始，所以用 `T 0` 代表課本的 T(1)。 -/

/-- T(n) = T(n-1) + 8, T(1) = 1 -/
def T1 : Nat → Nat
  | 0 => 1
  | n + 1 => T1 n + 8

/-- T1 n = 8n + 1，換回課本的編號（n → n-1）就是 T(n) = 8n - 7，所以是 O(n) -/
theorem T1_closed (n : Nat) : T1 n = 8 * n + 1 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp only [T1]
    omega

/-- T(n) = 2T(n-1) + 9, T(1) = 1 -/
def T2 : Nat → Nat
  | 0 => 1
  | n + 1 => 2 * T2 n + 9

/-- T2 n + 9 = 10 × 2ⁿ，換回課本的編號就是 T(n) = 5·2ⁿ - 9，所以是 O(2ⁿ) -/
theorem T2_closed (n : Nat) : T2 n + 9 = 10 * 2 ^ n := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp only [T2, Nat.pow_succ]
    omega

/-! ## 3. 奇偶性

用「存在」來定義：n 是偶數 ⇔ 存在 k 使得 n = 2k。
要證明 ∃，就給出那個 k（⟨k, 證明⟩）。 -/

def Even (n : Nat) : Prop := ∃ k, n = 2 * k
def Odd (n : Nat) : Prop := ∃ k, n = 2 * k + 1

/-- 偶數 + 偶數 = 偶數：2x + 2y = 2(x + y) -/
theorem even_add_even {a b : Nat} (ha : Even a) (hb : Even b) : Even (a + b) :=
  match ha, hb with
  | ⟨x, hx⟩, ⟨y, hy⟩ => ⟨x + y, by omega⟩

/-- 奇數 + 奇數 = 偶數：(2x+1) + (2y+1) = 2(x + y + 1) -/
theorem odd_add_odd {a b : Nat} (ha : Odd a) (hb : Odd b) : Even (a + b) :=
  match ha, hb with
  | ⟨x, hx⟩, ⟨y, hy⟩ => ⟨x + y + 1, by omega⟩

/-- 偶數乘上任何數還是偶數：2x · n = 2(x · n) -/
theorem even_mul {a : Nat} (n : Nat) (ha : Even a) : Even (a * n) :=
  match ha with
  | ⟨x, hx⟩ => ⟨x * n, by rw [hx, Nat.mul_assoc]⟩

/-- 每個自然數不是偶數就是奇數（用歸納法） -/
theorem even_or_odd (n : Nat) : Even n ∨ Odd n := by
  induction n with
  | zero => exact Or.inl ⟨0, rfl⟩
  | succ n ih =>
    cases ih with
    | inl h =>
      match h with
      | ⟨k, hk⟩ => exact Or.inr ⟨k, by omega⟩       -- 偶數 + 1 是奇數
    | inr h =>
      match h with
      | ⟨k, hk⟩ => exact Or.inl ⟨k + 1, by omega⟩   -- 奇數 + 1 是偶數

/-- 連續兩個數的乘積一定是偶數，所以高斯公式 n(n+1)/2 一定是整數 -/
theorem consecutive_product_even (n : Nat) : Even (n * (n + 1)) := by
  cases even_or_odd n with
  | inl h => exact even_mul (n + 1) h                 -- n 是偶數
  | inr h =>
    match h with
    | ⟨k, hk⟩ =>
      have h1 : Even (n + 1) := ⟨k + 1, by omega⟩     -- n 是奇數 ⇒ n+1 是偶數
      rw [Nat.mul_comm]
      exact even_mul n h1

/-! ## 4. 對角線論證：Cantor 定理

任何集合 α 都沒辦法「列出」自己所有的子集合。
（在 Lean 裡，α 的子集合就是函數 α → Prop。）

證明方法：假設 f 能列出全部子集合，就造一個「故意跟 f 唱反調」的集合
D = { x | x 不屬於 f(x) }。D 一定在清單上，假設 D = f(a)，
那問「a 屬不屬於 D」就會得到矛盾。

這和 week12 停機問題的證明是同一招：假設 isHalt 存在，
就寫一個故意唱反調的程式 U，再把 U 餵給自己。 -/

theorem cantor (α : Type) (f : α → (α → Prop)) : ¬ (∀ D : α → Prop, ∃ a, f a = D) := by
  intro hall
  -- 對角線集合：x 屬於 D ⇔ x 不屬於 f(x)
  match hall (fun x => ¬ f x x) with
  | ⟨a, ha⟩ =>
    -- a 屬於 f(a) ⇔ a 不屬於 f(a)
    have key : f a a = ¬ f a a := congrFun ha a
    have hn : ¬ f a a := fun h => (Eq.mp key h) h   -- 若 a ∈ f(a)，則 a ∉ f(a)，矛盾
    exact hn (Eq.mpr key hn)                         -- 所以 a ∉ f(a)，但這又推出 a ∈ f(a)

end Week13
