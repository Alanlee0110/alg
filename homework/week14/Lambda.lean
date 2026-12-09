/-!
# Lambda Calculus（Lean 4 版）

這個檔案用 Lean 4 重寫 week6 的 lambda.py，分成兩個部分：

* **Part 1：無型別 lambda calculus 直譯器**（對應 lambda.py）
  - `Term`：lambda 項（變數、抽象、套用）
  - `subst`：避免變數捕獲的代換（capture-avoiding substitution）
  - `step`：normal order（最左、最外層優先）的一步 β 化簡
  - 分詞器 + 遞迴下降語法分析器，可直接讀 week6 的 `.lc` 檔
  - 印出每一步化簡過程，並辨識 Church 數字 / 布林值

* **Part 2：在 Lean 型別系統裡的 Church 編碼 + 證明**（Python 做不到的部分）
  - 把 Church 數字定義成真正的 Lean 函數
  - 用 `rfl`、`induction` 讓 Lean 檢查 2+3=5、2×3=6、2^3=8，
    以及「對所有自然數都成立」的一般定理

執行方式（需先安裝 Lean 4）：

    lean --run Lambda.lean                    # 跑內建範例
    lean --run Lambda.lean ../week6/math.lc   # 跑 week6 的範例檔
    lean --run Lambda.lean ../week6/logic.lc
-/

namespace LC

/-! ## Part 1：無型別 lambda calculus 直譯器 -/

/-- lambda 項：變數 `x`、抽象 `λx.t`、套用 `t u` -/
inductive Term where
  | var : String → Term
  | lam : String → Term → Term
  | app : Term → Term → Term
  deriving Repr, BEq, Inhabited

open Term

/-- 自由變數 -/
def freeVars : Term → List String
  | var x => [x]
  | lam x b => (freeVars b).filter (· != x)
  | app f a => freeVars f ++ freeVars a

/-- 產生一個不在 `avoid` 裡的新名字：x → x' → x'' → ... -/
partial def freshName (x : String) (avoid : List String) : String :=
  let y := x ++ "'"
  if avoid.contains y then freshName y avoid else y

/-- `subst x s t`：把 t 裡自由出現的 x 換成 s，必要時把綁定變數改名（α 轉換）避免捕獲。
    因為改名後的 body 不是 t 的「結構子項」，Lean 無法自動證明會終止，所以標成 `partial`。 -/
partial def subst (x : String) (s : Term) : Term → Term
  | var y => if y == x then s else var y
  | app f a => app (subst x s f) (subst x s a)
  | lam y b =>
    if y == x then
      lam y b                                   -- x 被重新綁定，裡面的 x 不是自由的
    else if (freeVars s).contains y then
      let y' := freshName y (freeVars s ++ freeVars b ++ [x])
      lam y' (subst x s (subst y (var y') b))   -- 先改名再代換
    else
      lam y (subst x s b)

/-- normal order 的一步 β 化簡；已經是正規形式就回傳 `none`。
    遞迴都在結構子項上，所以這是一般的 `def`，Lean 會自動證明它一定終止。 -/
def step : Term → Option Term
  | app (lam x b) a => some (subst x a b)       -- β 化簡：(λx.b) a → b[x := a]
  | app f a =>
    match step f with
    | some f' => some (app f' a)
    | none => (step a).map (app f)
  | lam x b => (step b).map (lam x)
  | var _ => none

/-- 印出 lambda 項，只在需要的地方加括號 -/
def pretty (t : Term) (prec : Nat := 0) : String :=
  match t with
  | var x => x
  | lam x b =>
    let s := "λ" ++ x ++ "." ++ pretty b 0
    if prec > 0 then "(" ++ s ++ ")" else s
  | app f a =>
    let s := pretty f 1 ++ " " ++ pretty a 2
    if prec > 1 then "(" ++ s ++ ")" else s

instance : ToString Term := ⟨fun t => pretty t⟩

/-- 把定義過的名字（TRUE、PLUS…）展開成對應的 lambda 項；被 λ 綁定的同名變數不展開 -/
def expand (defs : List (String × Term)) (bound : List String) : Term → Term
  | var x => if bound.contains x then var x else (List.lookup x defs).getD (var x)
  | lam x b => lam x (expand defs (x :: bound) b)
  | app f a => app (expand defs bound f) (expand defs bound a)

/-- 辨識 Church 數字 `λf.λx.f (f (... x))`，回傳 f 被套用的次數 -/
def churchNat? : Term → Option Nat
  | lam f (lam x body) => count f x body
  | _ => none
where
  count (f x : String) : Term → Option Nat
    | var y => if y == x then some 0 else none
    | app (var g) b => if g == f then (count f x b).map (· + 1) else none
    | _ => none

/-- 辨識 Church 布林：TRUE = λx.λy.x，FALSE = λx.λy.y -/
def churchBool? : Term → Option Bool
  | lam x (lam y (var z)) =>
    if z == y then some false else if z == x then some true else none
  | _ => none

def describe (t : Term) : String :=
  let num := match churchNat? t with
    | some n => [s!"Church 數字 {n}"]
    | none => []
  let bool := match churchBool? t with
    | some true => ["布林值 TRUE"]
    | some false => ["布林值 FALSE"]
    | none => []
  " / ".intercalate (num ++ bool)

/-! ### 分詞器（tokenizer） -/

inductive Tok where
  | lam | dot | lp | rp | eq
  | ident (name : String)
  deriving BEq, Repr, Inhabited

def isIdentStart (c : Char) : Bool := c.isAlpha || c == '_'
def isIdentChar (c : Char) : Bool := c.isAlphanum || c == '_' || c == '\''

partial def tokenize : List Char → Except String (List Tok)
  | [] => pure []
  | c :: rest =>
    if c.isWhitespace then tokenize rest
    else if c == '\\' || c == 'λ' then (Tok.lam :: ·) <$> tokenize rest
    else if c == '.' then (Tok.dot :: ·) <$> tokenize rest
    else if c == '(' then (Tok.lp :: ·) <$> tokenize rest
    else if c == ')' then (Tok.rp :: ·) <$> tokenize rest
    else if c == '=' then (Tok.eq :: ·) <$> tokenize rest
    else if c == '-' && rest.head? == some '>' then (Tok.dot :: ·) <$> tokenize rest.tail
    else if isIdentStart c then
      let name := String.mk (c :: rest.takeWhile isIdentChar)
      (Tok.ident name :: ·) <$> tokenize (rest.dropWhile isIdentChar)
    else throw s!"無法識別的符號: {c}"

/-! ### 遞迴下降語法分析器（parser）
    expr := λ x y ... . expr | app
    app  := atom atom ...         （左結合：f a b = (f a) b）
    atom := 變數 | ( expr ) -/

/-- 讀取 λ 後面的參數列 -/
def takeParams : List Tok → List String × List Tok
  | Tok.ident x :: rest =>
    let (ps, r) := takeParams rest
    (x :: ps, r)
  | toks => ([], toks)

mutual
  partial def parseExpr : List Tok → Except String (Term × List Tok)
    | Tok.lam :: rest => do
      let (params, rest) := takeParams rest
      match rest with
      | Tok.dot :: rest =>
        let (body, rest) ← parseExpr rest
        pure (params.foldr Term.lam body, rest)   -- λx y.b = λx.λy.b
      | _ => throw "lambda 缺少 '.'"
    | toks => do
      let (t, rest) ← parseAtom toks
      parseAppLoop t rest

  partial def parseAppLoop (t : Term) : List Tok → Except String (Term × List Tok)
    | [] => pure (t, [])
    | Tok.rp :: rest => pure (t, Tok.rp :: rest)
    | Tok.lam :: rest => do                       -- 最後一個參數可以是 λ：f λx.x
      let (a, r) ← parseExpr (Tok.lam :: rest)
      pure (Term.app t a, r)
    | toks => do
      let (a, r) ← parseAtom toks
      parseAppLoop (Term.app t a) r

  partial def parseAtom : List Tok → Except String (Term × List Tok)
    | Tok.ident x :: rest => pure (Term.var x, rest)
    | Tok.lp :: rest => do
      let (e, r) ← parseExpr rest
      match r with
      | Tok.rp :: r => pure (e, r)
      | _ => throw "缺少 ')'"
    | [] => throw "表示式不完整"
    | t :: _ => throw s!"意外的符號: {repr t}"
end

def parseTokens (toks : List Tok) : Except String Term := do
  let (t, rest) ← parseExpr toks
  if rest.isEmpty then pure t else throw "多餘的符號（括號不對稱？）"

def parse (s : String) : Except String Term := do
  parseTokens (← tokenize s.toList)

/-! ### 執行與輸出 -/

def clip (s : String) (limit : Nat := 600) : String :=
  if s.length ≤ limit then s
  else s.take limit ++ s!" …(省略 {s.length - limit} 字元)"

def padLeft (s : String) (n : Nat) : String :=
  String.mk (List.replicate (n - s.length) ' ') ++ s

def rule : String := String.mk (List.replicate 64 '=')

/-- 一步一步做 β 化簡並印出過程，最多 maxSteps 步 -/
def evaluate (label : String) (t : Term) (maxSteps : Nat := 500) : IO Unit := do
  IO.println rule
  IO.println s!"程式: {label}"
  IO.println rule
  IO.println "[起始項]"
  IO.println s!"    {clip (pretty t)}"
  IO.println "[β 化簡]"
  let mut cur := t
  let mut steps := 0
  for _ in [0:maxSteps] do
    match step cur with
    | none => break
    | some nxt =>
      cur := nxt
      steps := steps + 1
      IO.println s!"  {padLeft (toString steps) 3}. {clip (pretty cur)}"
  if (step cur).isSome then
    IO.println s!"  (已達 {maxSteps} 步上限，尚未化簡完畢)"
  IO.println s!"[正規形式] (共 {steps} 步 β 化簡)"
  IO.println s!"    {clip (pretty cur)}"
  let d := describe cur
  if !d.isEmpty then IO.println s!"    => {d}"
  IO.println ""

/-- 執行一份 .lc 原始碼：`NAME = 項` 是定義，其他行是要化簡的運算式，`#` 之後是註解 -/
def runSource (src : String) : IO Unit := do
  let mut defs : List (String × Term) := []
  for raw in src.splitOn "\n" do
    let line := ((raw.splitOn "#").headD "").trim
    if line.isEmpty then continue
    match tokenize line.toList with
    | .error e => IO.println s!"語法錯誤 ({line}): {e}"
    | .ok (Tok.ident name :: Tok.eq :: rhs) =>
      match parseTokens rhs with
      | .ok t => defs := (name, expand defs [] t) :: defs
      | .error e => IO.println s!"語法錯誤 ({line}): {e}"
    | .ok toks =>
      match parseTokens toks with
      | .ok t => evaluate line (expand defs [] t)
      | .error e => IO.println s!"語法錯誤 ({line}): {e}"

def demo : String := "
TRUE  = λx.λy.x
FALSE = λx.λy.y
IF    = λp.λa.λb.p a b
NOT   = λp.p FALSE TRUE

ZERO  = λf.λx.x
ONE   = λf.λx.f x
TWO   = λf.λx.f (f x)
THREE = λf.λx.f (f (f x))
FIVE  = λf.λx.f (f (f (f (f x))))

SUCC   = λn.λf.λx.f (n f x)
PLUS   = λm.λn.λf.λx.m f (n f x)
MULT   = λm.λn.λf.m (n f)
POW    = λb.λe.e b
PRED   = λn.λf.λx.n (λg.λh.h (g f)) (λu.x) (λu.u)
SUB    = λm.λn.n PRED m
ISZERO = λn.n (λx.FALSE) TRUE

ISZERO ZERO
PLUS TWO THREE
MULT TWO THREE
POW TWO THREE
PRED THREE
SUB FIVE TWO
"

end LC

/-! ## Part 2：在 Lean 型別系統裡的 Church 編碼 + 證明

Part 1 是把 lambda 項當成「資料」來操作；這裡則直接用 Lean 自己的函數當 lambda 項。
Lean 的核心就是一個有型別的 lambda calculus，所以 Church 編碼可以直接寫出來，
而且 Lean 會在編譯時檢查下面每一個 `theorem`，證明不對就編譯失敗。 -/

namespace Church

/-- Church 數字 n：給定任意型別 α、函數 f、起始值 x，把 f 套用 n 次 -/
def Num := (α : Type) → (α → α) → α → α

def zero : Num := fun _ _ x => x
def succ (n : Num) : Num := fun α f x => f (n α f x)
def plus (m n : Num) : Num := fun α f x => m α f (n α f x)
def mult (m n : Num) : Num := fun α f => m α (n α f)
def pow (b e : Num) : Num := fun α => e (α → α) (b α)

def one : Num := succ zero
def two : Num := succ one
def three : Num := succ two

/-- 解碼：把「套用 n 次」用在 Nat.succ 和 0 上，就得到 n -/
def toNat (n : Num) : Nat := n Nat Nat.succ 0

/-- 編碼：自然數 → Church 數字 -/
def ofNat : Nat → Num
  | 0 => zero
  | k + 1 => succ (ofNat k)

/-! ### 具體計算：Lean 直接把兩邊算出來比對（rfl = 依定義相等） -/

theorem two_plus_three : toNat (plus two three) = 5 := rfl
theorem two_mult_three : toNat (mult two three) = 6 := rfl
theorem two_pow_three  : toNat (pow two three) = 8 := rfl

/-! ### 一般定理：對「所有」自然數都成立，Python 只能測幾個例子，Lean 可以證明 -/

/-- succ 一定讓數字加 1 -/
theorem toNat_succ (n : Num) : toNat (succ n) = toNat n + 1 := rfl

/-- 編碼後再解碼會回到原本的數字 -/
theorem toNat_ofNat (k : Nat) : toNat (ofNat k) = k := by
  induction k with
  | zero => rfl
  | succ k ih => simp only [ofNat, toNat_succ, ih]

/-- Church 加法真的是加法：對任意 a 與任意 Church 數字 n 都成立 -/
theorem toNat_plus (a : Nat) (n : Num) : toNat (plus (ofNat a) n) = a + toNat n := by
  induction a with
  | zero =>
    show toNat n = 0 + toNat n
    simp
  | succ a ih =>
    show toNat (plus (ofNat a) n) + 1 = a + 1 + toNat n
    rw [ih]
    omega

end Church

/-! ## 程式進入點 -/

open LC in
def main (args : List String) : IO Unit := do
  match args with
  | path :: _ => runSource (← IO.FS.readFile path)
  | [] => runSource demo
  -- Part 2 的定理在編譯時就檢查過了；這裡順便印出解碼結果
  IO.println "[Part 2] Lean 型別系統中的 Church 數字（定理皆已通過編譯檢查）："
  IO.println s!"  2 + 3 = {Church.toNat (Church.plus Church.two Church.three)}"
  IO.println s!"  2 × 3 = {Church.toNat (Church.mult Church.two Church.three)}"
  IO.println s!"  2 ^ 3 = {Church.toNat (Church.pow Church.two Church.three)}"
