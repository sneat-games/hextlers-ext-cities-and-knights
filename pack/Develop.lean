-- specscore:formalizes feature/cities-and-knights#req:develop
-- A site is either vacant or occupied. A development must name a real piece.
inductive Piece where
  | one | two | three | settlement | city | metropolis
  deriving DecidableEq

inductive Slot where | ready | spent
  deriving DecidableEq

inductive Decision where | spent | foreignSite | invalid | developed
  deriving DecidableEq

structure Change where
  before : Option Piece
  after : Piece
  own : Bool

structure Outcome where
  decision : Decision
  slot : Slot
  events : List Change

def legal : Option Piece → Piece → Bool
  | none, .one | some .one, .two | some .two, .three => true
  | some .settlement, .city | some .city, .metropolis => true
  | _, _ => false

def step (c : Change) (s : Slot) : Outcome :=
  if s == .spent then ⟨.spent, s, []⟩
  else if !c.own then ⟨.foreignSite, s, []⟩
  else if legal c.before c.after then ⟨.developed, .spent, [c]⟩
  else ⟨.invalid, s, []⟩

theorem success (c : Change) (s : Slot) :
    (step c s).decision = .developed ↔
      s = .ready ∧ c.own ∧ legal c.before c.after := by
  cases s <;> cases h : c.own <;> cases t : legal c.before c.after <;> simp [step, h, t]

theorem rejection (c : Change) (s : Slot) :
    (step c s).decision ≠ .developed → (step c s).slot = s ∧ (step c s).events = [] := by
  cases s <;> cases h : c.own <;> cases t : legal c.before c.after <;> simp [step, h, t]

theorem once (c : Change) (s : Slot) :
    (step c s).decision = .developed →
      (step c s).events = [c] ∧ (step c s).slot = .spent ∧
      (step c (step c s).slot).decision = .spent := by
  cases s <;> cases h : c.own <;> cases t : legal c.before c.after <;> simp [step, h, t]

#print axioms success
#print axioms rejection
#print axioms once

def piece : Piece → String
  | .one => "1" | .two => "2" | .three => "3"
  | .settlement => "settlement" | .city => "city" | .metropolis => "metropolis"

def Change.key (c : Change) : String :=
  String.intercalate " " [c.before.elim "vacant" piece, piece c.after,
    if c.own then "own" else "enemy"]

def slotName : Slot → String
  | .ready => "ready" | .spent => "spent"

def reason : Decision → String
  | .spent => "spent" | .foreignSite => "own-site-required"
  | .invalid => "invalid-step" | .developed => "developed"

-- specscore:formalizes feature/cities-and-knights#req:guilds
def guild (tile : Nat) : Nat :=
  if [1,4,7,10,13,16].contains tile then 2 else tile % 2

def income (base : Nat) : Nat := if base = 2 ∨ base = 3 then 1 else 0

-- specscore:formalizes feature/cities-and-knights#req:improvements
def reward (track : Nat) : Nat × Nat :=
  match track with
  | 0 => (1,1)
  | 1 => (0,2)
  | _ => (3,0)

def eligible (city : Bool) (level target goods : Nat) : Prop :=
  city ∧ target = level + 1 ∧ target ≤ 5 ∧ target ≤ goods

instance (c : Bool) (l t g : Nat) : Decidable (eligible c l t g) := by
  unfold eligible
  infer_instance

def unlock (science politics trade : Nat) : Bool :=
  science ≥ 2 || politics ≥ 2 || trade ≥ 2

theorem improvement (c : Bool) (l t g : Nat) (ok : eligible c l t g) :
    l < t ∧ t ≤ 5 ∧ g - t + t = g := by
  unfold eligible at ok
  omega

theorem pause (l t g : Nat) : ¬eligible false l t g := by
  simp [eligible]

def showCity : IO Unit := do
  for i in [:19] do
    for base in [:4] do
      IO.println s!"guild {i} {base} {guild i} {income base}"
  for a in [:6] do
    for b in [:6] do
      for c in [:6] do
        IO.println s!"unlock {a} {b} {c} {unlock a b c}"
  for j in [:3] do
    for city in [false,true] do
      for l in [:6] do
        for t in [:7] do
          for g in [:7] do
            let key := s!"improve {j} {city} {l} {t} {g}"
            if eligible city l t g then
              IO.println s!"{key} true {t} {g-t} {(reward j).1} {(reward j).2}"
            else
              IO.println s!"{key} false {l} {g} 0 0"

def main (args : List String) : IO Unit := do
  if args == ["city"] then
    return ← showCity
  let pieces := [Piece.one, .two, .three, .settlement, .city, .metropolis]
  for before in none :: pieces.map some do
    for after in pieces do
      for own in [true, false] do
        for s in [Slot.ready, .spent] do
          let c : Change := ⟨before, after, own⟩
          let o := step c s
          let ev := o.events.map fun x => "cities-and-knights#req:develop piece.developed " ++ x.key
          IO.println (String.intercalate "|" ([c.key ++ " " ++ slotName s,
            reason o.decision, slotName o.slot] ++ ev))
