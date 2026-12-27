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

-- Slots 0–5 are wood, stone, brick, iron, grain and wool.
-- Standard pays the first resource. This model describes the extra card.
inductive Terrain where
  | desert
  | productive (resource : Fin 6)

def terrainGuild : Terrain → Option (Fin 3)
  | .desert => none
  | .productive resource =>
    match resource.val with
    | 0 => some 0 -- paper
    | 1 => some 1 -- coin
    | 5 => some 2 -- cloth
    | _ => none

def cityBonus (terrain : Terrain) (base : Fin 4) : List Nat :=
  match terrain with
  | .desert => List.replicate 9 0
  | .productive resource =>
    let slot := match terrainGuild terrain with
      | some commodity => 6 + commodity.val
      | none => resource.val
    (List.range 9).map fun i => if i = slot then income base.val else 0

theorem desertPaysNothing (base : Fin 4) :
    terrainGuild .desert = none ∧ cityBonus .desert base = List.replicate 9 0 :=
  ⟨rfl, rfl⟩

theorem exactlyOneBonus : ∀ r : Fin 6, ∀ b : Fin 4,
    (cityBonus (.productive r) b).sum = (if b.val ≥ 2 then 1 else 0) := by decide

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

-- specscore:formalizes feature/cities-and-knights#req:events
def earns (red event score held level : Nat) : Bool :=
  decide (1 ≤ red ∧ red ≤ 6 ∧ 1 ≤ event ∧ event ≤ 3 ∧
          0 < score ∧ held = 0 ∧ 1 ≤ level ∧ level ≤ 5 ∧ red ≤ level + 1)

theorem awardRequiresEmpty (red event score held level : Nat)
    (h : earns red event score held level) : score > 0 ∧ held = 0 := by
  simp [earns] at h
  omega

theorem quietFace (red event score held level : Nat) (h : 4 ≤ event) :
    earns red event score held level = false := by
  simp [earns]
  omega

theorem exactThreshold (red event level : Nat) (r : red ∈ [1,2,3,4,5,6])
    (e : event ∈ [1,2,3]) (l : level ≤ 5) :
    earns red event 1 0 level ↔ 0 < level ∧ red ≤ level + 1 := by
  simp [earns] at *
  omega

def cityEvent (active red event : Nat) (scores cards : List Nat) (levels : List (List Nat)) :
    List Nat × List Nat :=
  let seats := (List.range (scores.length - 1)).map Nat.succ
  let order := seats.drop (active - 1) ++ seats.take (active - 1)
  let awards := order.filter fun seat =>
    earns red event (scores[seat]?.getD 0) (cards[seat]?.getD 0)
      ((levels[seat]?.getD [])[event - 1]?.getD 0)
  let after := cards.zipIdx.map fun (card, seat) => if awards.contains seat then 1 else card
  (awards, after)

def showEvents : IO Unit := do
  for red in [1:7] do
    for event in [1:7] do
      for track in [:3] do
        for level in [:6] do
          for score in [0,1] do
            for held in [0,1] do
              let tested := (List.range 3).map fun i => if i = track then level else 0
              let levels := [[], [5,5,5], [0,0,0], tested, [5,5,5]]
              let (awards, after) := cityEvent 3 red event [0,1,1,score,1] [0,0,0,held,0] levels
              IO.println s!"{red} {event} {track} {level} {score} {held} {awards} {after}"

def showTerrain : IO Unit := do
  for tile in Terrain.desert :: (List.finRange 6).map Terrain.productive do
    let key := match tile with
      | .desert => "-1"
      | .productive r => toString r.val
    let tag := (terrainGuild tile).elim "-1" fun j => toString j.val
    for b in List.finRange 4 do
      IO.println s!"{key} {b.val} {tag} {cityBonus tile b}"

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

-- specscore:formalizes feature/cities-and-knights#req:walls
def wallLimit (count : Nat) := 7 + 2 * count

def standing (own : Bool) (base : Nat) : Bool :=
  own && (base == 2 || base == 3)

def canBuild (own built : Bool) (base count bricks : Nat) : Bool :=
  standing own base && !built && count < 3 && bricks ≥ 2

theorem protectedHand (own built : Bool) (base count bricks : Nat)
    (h : canBuild own built base count bricks) :
    wallLimit (count+1) = wallLimit count + 2 ∧ wallLimit (count+1) ≤ 13 ∧
    bricks - 2 + 2 = bricks := by
  simp [canBuild] at h
  unfold wallLimit
  omega

def showWalls : IO Unit := do
  for own in [false,true] do
    for base in [:4] do
      for count in [:4] do
        for bricks in [:4] do
          let ok := canBuild own false base count bricks
          let after := count + (if ok then 1 else 0)
          let paid := if ok then 2 else 0
          let prefixRow := s!"{own} {base} {count} {bricks} {ok} {bricks-paid} {wallLimit after}"
          -- If one additional wall had been present, would it survive?
          IO.println s!"{prefixRow} {standing own base}"

def main (args : List String) : IO Unit := do
  if args == ["walls"] then
    return ← showWalls
  if args == ["terrain"] then
    return ← showTerrain
  if args == ["events"] then
    return ← showEvents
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
