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

def main : IO Unit := do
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
