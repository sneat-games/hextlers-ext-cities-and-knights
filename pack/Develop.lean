import Lean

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

-- specscore:formalizes feature/cities-and-knights#req:metropolis
namespace Classic

-- Rewards kept by the host stop at the supply of 19 cards of a kind.
def paid (amount held : Nat) : Nat := min amount (19 - held)

theorem supplyHolds (amount held : Nat) (h : held ≤ 19) : held + paid amount held ≤ 19 := by
  unfold paid
  omega

-- Any city or metropolis allows an improvement. Without one all tracks pause.
def mayImprove (bases : List Nat) (level goods : Nat) : Bool :=
  bases.any (fun base => base ≥ 2) && level < 5 && goods ≥ level + 1

theorem pausedWithoutCity (bases : List Nat) (level goods : Nat) (h : ∀ base ∈ bases, base < 2) :
    mayImprove bases level goods = false := by
  have none : bases.any (fun base => base ≥ 2) = false := by
    simp only [List.any_eq_false, decide_eq_true_eq]
    intro base member
    have := h base member
    omega
  simp [mayImprove, none]

-- A title whose site is no metropolis any more is vacant.
def keepsTitle (base : Nat) : Bool := base == 3

-- Classic games pay nothing for an improvement unless the host keeps the bonus.
def reward (classic bonus : Bool) (track : Nat) : Nat × Nat :=
  if classic && !bonus then (0,0) else _root_.reward track

theorem nothingByDefault (track : Nat) : reward true false track = (0,0) := rfl

theorem bonusKeepsReward (classic : Bool) (track : Nat) :
    reward classic true track = _root_.reward track := by cases classic <;> rfl

inductive Title where | none | keep | blocked | claim
  deriving DecidableEq

-- The holder's level is zero while nobody has the metropolis of the track.
def title (target : Nat) (holds : Bool) (holder : Nat) (free : Bool) : Title :=
  if target < 4 then .none
  else if holds then .keep
  else if !free then .blocked
  else if holder = 0 ∨ (target = 5 ∧ holder < 5) then .claim
  else .none

theorem lastLevelIsSafe (target : Nat) (free : Bool) : title target false 5 free ≠ .claim := by
  unfold title
  cases free <;> simp <;> split <;> simp

theorem levelFourTakesNothing (holder : Nat) (free : Bool) (h : 0 < holder) :
    title 4 false holder free ≠ .claim := by
  have : holder ≠ 0 := by omega
  cases free <;> simp [title, this]

theorem levelFiveTakes (holder : Nat) (h : holder < 5) : title 5 false holder true = .claim := by
  simp [title, h]

theorem claimNeedsCity (target holder : Nat) (holds : Bool) :
    title target holds holder false ≠ .claim := by
  cases holds <;> simp [title] <;> split <;> simp

def points (classic : Bool) (base : Nat) : Nat := base + (if classic ∧ base = 3 then 1 else 0)

theorem twoMoreThanTheCity : points true 3 = points true 2 + 2 := rfl

-- Moving a title: the new host is a metropolis, the old one a city again.
def moveTitle (bases : List Nat) (old : Option Nat) (new : Nat) : List Nat :=
  bases.zipIdx.map fun (base, i) => if i = new then 3 else if old = some i then 2 else base

-- A lost attack takes ordinary cities only.
def pillageable (base : Nat) : Bool := base == 2

theorem oldHostOpensAgain (bases : List Nat) (old new : Nat) (h : old < bases.length) (n : old ≠ new) :
    ((moveTitle bases (some old) new)[old]?).map pillageable = some true := by
  simp [moveTitle, h, n, pillageable]

theorem newHostIsSafe (bases : List Nat) (old : Option Nat) (new : Nat) (h : new < bases.length) :
    ((moveTitle bases old new)[new]?).map pillageable = some false := by
  simp [moveTitle, h, pillageable]

-- Seat one owns sites zero and one, seat two owns two and three.
def openTo (seat : Nat) (bases : List Nat) : List Nat :=
  (bases.zipIdx.filter fun (base, i) => pillageable base && i / 2 + 1 == seat).map Prod.snd

-- specscore:formalizes feature/cities-and-knights#req:level-three
def commodityRate (level rate : Nat) : Nat := if level ≥ 3 then min rate 2 else rate

def relief (alive : Bool) (level received : Nat) : Bool := alive && level ≥ 3 && received == 0

theorem incomeEndsTheChoice (alive : Bool) (level received : Nat) (h : 0 < received) :
    relief alive level received = false := by
  have : received ≠ 0 := by omega
  simp [relief, this]

def Title.name : Title → String
  | .none => "none" | .keep => "keep" | .blocked => "blocked" | .claim => "claim"

def showRules : IO Unit := do
  for target in [1:6] do
    for holds in [false,true] do
      for holder in [:6] do
        for free in [false,true] do
          IO.println s!"title {target} {holds} {holder} {free} {(title target holds holder free).name}"
  for classic in [false,true] do
    for base in [:4] do
      IO.println s!"points {classic} {base} {points classic base}"
    for bonus in [false,true] do
      for track in [:3] do
        let paid := reward classic bonus track
        IO.println s!"reward {classic} {bonus} {track} {paid.1} {paid.2}"
  for level in [:6] do
    for rate in [2:5] do
      IO.println s!"rate {level} {rate} {commodityRate level rate}"
  for alive in [false,true] do
    for level in [:6] do
      for received in [:3] do
        IO.println s!"relief {alive} {level} {received} {relief alive level received}"

-- Science level three: who chooses, in which order, and from what.
def clockwise (roller seats : Nat) : List Nat :=
  (List.range seats).map fun i => (roller - 1 + i) % seats + 1

def choosers (roller seats : Nat) (due : Nat → Bool) : List Nat := (clockwise roller seats).filter due

theorem rollerFirst (seats : Nat) (h : 0 < seats) (due : Nat → Bool) (d : due 1) :
    (choosers 1 seats due).head? = some 1 := by
  cases seats with
  | zero => omega
  | succ n => simp [choosers, clockwise, List.range_succ_eq_map, d]

theorem onlyDueSeats (roller seats seat : Nat) (due : Nat → Bool)
    (h : seat ∈ choosers roller seats due) : due seat = true := by
  simp [choosers] at h
  exact h.2

-- The menu lists the kinds of the market that the supply still has.
def reliefMenu (kinds : List Nat) (held : Nat → Nat) : List Nat :=
  kinds.filter fun k => k < 6 && held k < 19

theorem neverSoldOut (kinds : List Nat) (held : Nat → Nat) (k : Nat)
    (h : k ∈ reliefMenu kinds held) : k < 6 ∧ held k < 19 := by
  simp [reliefMenu] at h
  exact h.2

-- The seat may decline. That move comes last, so a timeout takes a card.
def reliefMoves (kinds : List Nat) (held : Nat → Nat) : List (Option Nat) :=
  (reliefMenu kinds held).map some ++ [none]

theorem mayDecline (kinds : List Nat) (held : Nat → Nat) : (reliefMoves kinds held).getLast? = some none := by
  simp [reliefMoves]

theorem timeoutTakesCard (kinds : List Nat) (held : Nat → Nat) (h : reliefMenu kinds held ≠ []) :
    ∃ k, (reliefMoves kinds held).head? = some (some k) := by
  cases menu : reliefMenu kinds held with
  | nil => exact absurd menu h
  | cons k rest => exact ⟨k, by simp [reliefMoves, menu]⟩

-- Every chooser takes the first kind. The next one sees a smaller supply.
def reliefRun (kinds : List Nat) : List Nat → (Nat → Nat) → List (Nat × Option Nat)
  | [], _ => []
  | seat :: rest, held =>
    match reliefMenu kinds held with
    | [] => (seat, none) :: reliefRun kinds rest held
    | k :: _ => (seat, some k) :: reliefRun kinds rest (fun i => held i + if i = k then 1 else 0)

-- The desert has no kind.
def merchantTile (classic : Bool) (kind : Option Nat) (beside : Bool) : Bool :=
  beside && (classic || kind.isSome)

theorem desertNeedsHome (kind : Option Nat) : merchantTile true kind false = false := rfl

-- Quayside Barter over one turn. Seat two has commodities, seat three has none.
structure Barter where
  copies : Nat
  stock : Nat
  used : List Nat
  isOpen : Bool
  choosing : Bool
  ousted : Bool := false -- seat three has lost its last home

inductive Deal where | play | pass | offer (seat : Nat) | later | reopen | gain | oust | finish
  deriving DecidableEq

def Barter.left (b : Barter) : List Nat :=
  (if b.ousted then [2] else [2,3]).filter fun seat => !b.used.contains seat

def Barter.pending (b : Barter) : Bool := b.isOpen && !b.left.isEmpty

def Barter.moves (b : Barter) : List Deal :=
  if b.choosing then
    [.pass] ++ (if b.stock > 0 then b.left.map .offer else []) ++ [.later]
  else
    (if b.copies > 0 && !b.pending then [.play] else []) ++
    (if b.pending && b.stock > 0 then [.reopen] else []) ++
    (if b.stock = 0 then [.gain] else []) ++ (if b.ousted then [] else [.oust]) ++ [.finish]

def Barter.step (b : Barter) : Deal → Barter
  | .play => { b with copies := b.copies - 1, used := [], choosing := true }
  | .pass => { b with isOpen := false, choosing := false }
  | .later => { b with isOpen := true, choosing := false }
  | .reopen => { b with choosing := true }
  | .gain => { b with stock := b.stock + 1 }
  | .oust => { b with ousted := true }
  | .finish => { b with used := [], isOpen := false }
  | .offer seat =>
    let after := { b with used := b.used ++ [seat], stock := if seat = 2 then b.stock - 1 else b.stock }
    let more := !after.left.isEmpty
    { after with choosing := more && after.stock > 0, isOpen := more && after.stock = 0 }

theorem oneOfferEach (b : Barter) (seat : Nat) (h : seat ∈ b.used) : Deal.offer seat ∉ b.moves := by
  have closed : seat ∉ b.left := by simp [Barter.left, h]
  unfold Barter.moves
  cases b.choosing
  · simp
    repeat' split
    all_goals simp
  · by_cases s : b.stock > 0 <;> simp [s, closed]

theorem laterKeepsOffers (b : Barter) : (b.step .later).left = b.left := rfl

theorem reopeningPlaysNoCard (b : Barter) : (b.step .reopen).copies = b.copies := rfl

theorem passClosesBarter (b : Barter) : Deal.reopen ∉ (b.step .pass).moves := by
  by_cases s : b.stock = 0 <;> by_cases c : 0 < b.copies <;> by_cases o : b.ousted <;>
    simp [Barter.moves, Barter.step, Barter.pending, s, c, o]

-- A second copy is never locked by offers that nobody can receive.
theorem secondCopyFree (b : Barter) (c : 0 < b.copies) (i : b.choosing = false) (l : b.left = []) :
    Deal.play ∈ b.moves := by
  simp [Barter.moves, Barter.pending, c, i, l]

-- Running out of resources keeps the offers that are left.
theorem emptyHandKeepsOffers (b : Barter) (seat : Nat)
    (l : (b.step (.offer seat)).left ≠ []) (e : (b.step (.offer seat)).stock = 0) :
    (b.step (.offer seat)).pending = true := by
  simp only [Barter.step, Barter.pending, Barter.left] at *
  simp_all
  exact l

def Deal.name : Deal → String
  | .play => "play" | .pass => "pass" | .offer seat => s!"offer{seat}" | .later => "later"
  | .reopen => "reopen" | .gain => "gain" | .oust => "oust" | .finish => "finish"

def Barter.explore (b : Barter) (path : String) : Nat → List String
  | 0 => []
  | depth + 1 =>
    let names := String.intercalate "," (b.moves.map Deal.name)
    s!"barter {path} {b.copies} {b.stock} {b.isOpen} {names}" ::
      b.moves.flatMap fun m => if m = .finish then [] else (b.step m).explore (path ++ "/" ++ m.name) depth

def barterRows : List String :=
  [0,1,2].flatMap fun stock => (Barter.mk 2 stock [] false false false).explore (toString stock) 7

def showTurns : IO Unit := do
  for roller in [1:4] do
    for mask in [:8] do
      let due := fun seat => (mask / 2 ^ (seat - 1)) % 2 == 1
      IO.println s!"order {roller} {mask} {choosers roller 3 due}"
  for iron in [false,true] do
    let kinds := [0,2,1,4,5] ++ (if iron then [3] else []) ++ [6,7,8]
    for mask in [:64] do
      let held := fun k => if (mask / 2 ^ k) % 2 == 1 then 19 else 18
      let moves := (reliefMoves kinds held).map fun kind => (kind.map toString).getD "pass"
      IO.println s!"menu {iron} {mask} {String.intercalate "," moves}"
  for left in [:4] do
    let held := fun k => if k = 4 then 19 - left else 19
    let run := reliefRun [0,2,1,4,5,6,7,8] (choosers 2 3 (fun _ => true)) held
    let text := run.map fun (seat, kind) => s!"{seat}:{(kind.map toString).getD "pass"}"
    IO.println s!"run {left} {String.intercalate "," text}"
  for classic in [false,true] do
    for kind in [none, some 0, some 1, some 2, some 3, some 4, some 5] do
      for beside in [false,true] do
        IO.println s!"merchant {classic} {(kind.map toString).getD "-1"} {beside} {merchantTile classic kind beside}"
  for old in [none, some 0, some 1] do
    for other in [1,2] do
      for new in [2,3] do
        let before := match old with
          | none => [2,other,2,2]
          | some host => [0,1].map (fun i => if i = host then 3 else other) ++ [2,2]
        let after := moveTitle before old new
        let open_ := [before, after].flatMap fun bases => [openTo 1 bases, openTo 2 bases]
        IO.println s!"pillage {(old.map toString).getD "-1"} {other} {new} {open_}"
  for track in [:3] do
    for held in [16:20] do
      let (wood, stone) := reward true true track
      IO.println s!"clamp {track} {held} {paid wood held} {paid stone held}"
  for a in [1,2] do
    for b in [1,2] do
      for level in [:3] do
        for goods in [:4] do
          IO.println s!"pause {a} {b} {level} {goods} {mayImprove [a,b] level goods}"
  for base in [:4] do
    IO.println s!"title-site {base} {keepsTitle base}"
  for row in barterRows do
    IO.println row

end Classic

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

-- specscore:formalizes feature/cities-and-knights#req:progress-decks
namespace Progress

inductive Timing where | beforeRoll | action | onDraw
  deriving DecidableEq, Repr

inductive Discipline where | science | politics | commerce
  deriving DecidableEq, Repr

structure Card where
  id : String
  name : String
  deck : Discipline
  copies : Nat
  timing : Timing

open Discipline Timing

def catalog : List Card := [
  ⟨"dialwright", "Dialwright", science, 2, beforeRoll⟩,
  ⟨"hoistwright", "Hoistwright", science, 2, action⟩,
  ⟨"bastion-works", "Bastion Works", science, 1, action⟩,
  ⟨"contour-survey", "Contour Survey", science, 2, action⟩,
  ⟨"catchment", "Catchment", science, 2, action⟩,
  ⟨"ward-clinic", "Ward Clinic", science, 2, action⟩,
  ⟨"quarry-charter", "Quarry Charter", science, 2, action⟩,
  ⟨"paver-crews", "Paver Crews", science, 2, action⟩,
  ⟨"forge-tutors", "Forge Tutors", science, 2, action⟩,
  ⟨"public-archive", "Public Archive", science, 1, onDraw⟩,
  ⟨"right-of-way", "Right of Way", politics, 2, action⟩,
  ⟨"mustering-call", "Mustering Call", politics, 2, action⟩,
  ⟨"quiet-inquiry", "Quiet Inquiry", politics, 3, action⟩,
  ⟨"border-writ", "Border Writ", politics, 2, action⟩,
  ⟨"seizure-order", "Seizure Order", politics, 2, action⟩,
  ⟨"roving-levy", "Roving Levy", politics, 2, action⟩,
  ⟨"pledge-levy", "Pledge Levy", politics, 2, action⟩,
  ⟨"civic-charter", "Civic Charter", politics, 1, onDraw⟩,
  ⟨"tribute-feast", "Tribute Feast", politics, 2, action⟩,
  ⟨"quayside-barter", "Quayside Barter", commerce, 2, action⟩,
  ⟨"tithe-audit", "Tithe Audit", commerce, 2, action⟩,
  ⟨"market-steward", "Market Steward", commerce, 6, action⟩,
  ⟨"convoy-license", "Convoy License", commerce, 2, action⟩,
  ⟨"bulk-requisition", "Bulk Requisition", commerce, 4, action⟩,
  ⟨"guild-requisition", "Guild Requisition", commerce, 2, action⟩]

def deck (d : Discipline) : List String :=
  catalog.flatMap fun c => if c.deck = d then List.replicate c.copies c.id else []

theorem deckLengths : [science, politics, commerce].map (fun d => (deck d).length) = [18,18,18] := by
  decide

theorem uniqueCardIDs : (catalog.map Card.id).Nodup := by
  decide

def eligible (score level red : Nat) : Bool :=
  decide (score > 0 ∧ level > 0 ∧ level ≤ 5 ∧ red > 0 ∧ red ≤ level + 1)

theorem inclusive (level : Nat) (h : 0 < level ∧ level ≤ 5) : eligible 1 level (level + 1) := by
  simp [eligible]
  omega

def playable (owned ranBefore rolled : Bool) (t : Timing) : Bool :=
  owned && match t with
  | .beforeRoll => ranBefore
  | .action => !ranBefore && rolled
  | .onDraw => false

theorem onlyDialwrightBefore :
    (catalog.filter (fun c => playable true true false c.timing)).map Card.id = ["dialwright"] := by
  decide

def draw (held points : Nat) (top : Option Timing) : Nat × Nat :=
  match top with
  | none => (held, points)
  | some .onDraw => (held, points + 1)
  | some _ => (held + 1, points)

theorem revealedExempt (held points : Nat) : (draw held points (some .onDraw)).1 = held := rfl

def excess (held : Nat) := held - 4

def recycle (earlier : List String) (card : String) (suffix pile : List String) : List String × List String :=
  (earlier ++ suffix, pile ++ [card])

theorem recycleConserves (earlier : List String) (card : String) (suffix pile : List String) :
    (recycle earlier card suffix pile).1.length + (recycle earlier card suffix pile).2.length =
    (earlier ++ card :: suffix).length + pile.length := by
  simp [recycle]
  omega

-- specscore:formalizes feature/cities-and-knights#req:science-cards
def selectDice (selected : Option (Nat × Nat)) (white red event : Nat) : List Nat :=
  let (w,r) := selected.getD (white,red)
  [w,r,event]

theorem preservesEvent (selected : Option (Nat × Nat)) (white red event : Nat) :
    (selectDice selected white red event)[2]? = some event := by
  rfl

def cranePrice (base : Nat) (used : Bool) : Nat := base - (if used then 1 else 0)

-- Purchases in one turn after some copies of a discount card. Each uses one.
def discounted (copies : Nat) : Nat → List Bool
  | 0 => []
  | purchases+1 => (0 < copies : Bool) :: discounted (copies - 1) purchases

theorem oneCopyEach (copies purchases : Nat) :
    (discounted copies purchases).countP id = min copies purchases := by
  induction purchases generalizing copies with
  | zero => simp [discounted]
  | succ n ih =>
    cases copies with
    | zero => simp [discounted, ih]
    | succ c => simp [discounted, ih]

-- Released games kept one copy at most.
def discounts (classic : Bool) (copies purchases : Nat) : List Bool :=
  discounted (if classic then copies else min copies 1) purchases

def showDiscounts : IO Unit := do
  for classic in [false,true] do
    for copies in [:3] do
      for purchases in [:4] do
        IO.println (discounts classic copies purchases)

def clinicPrice (base : List Nat) (used : Bool) : List Nat :=
  if used then base.zipIdx.map (fun (n, i) => if i = 1 then min n 2 else if i = 4 then min n 1 else n)
  else base

theorem clinicPreservesIron : ∀ iron : Nat,
    (clinicPrice [0,3,0,iron,2,0] true)[3]? = some iron := by
  intro iron
  rfl

def eligibleNumbers (kind pip : Nat) : Bool := kind < 6 && [3,4,5,9,10,11].contains pip

theorem ironSevenProtected : eligibleNumbers 3 7 = false := rfl

def harvest (neighbours heldInPlay : Nat) : Nat := min (neighbours * 2) (19 - heldInPlay)

theorem supplyBound (neighbours heldInPlay : Nat) : harvest neighbours heldInPlay ≤ 19-heldInPlay := by
  exact Nat.min_le_right ..

def freeWall (own : Bool) (base walls : Nat) : Bool := own && (base == 2 || base == 3) && walls < 3

def legalRoad (openEdge ownA ownB available : Bool) : Bool := openEdge && available && (ownA || ownB)

def promotion (rank stock politics : Nat) (promoted : Bool) : Bool :=
  !promoted && rank < 3 && stock < 2 && (rank < 2 || politics ≥ 3)

theorem oncePerTurn (rank stock politics : Nat) : promotion rank stock politics true = false := by
  simp [promotion]

-- specscore:formalizes feature/cities-and-knights#req:commerce-cards
def higher (score target : Nat) : Bool := target > score

def levy (limit held : Nat) : Nat := min limit held

theorem levyConserves (limit held : Nat) : held - levy limit held + levy limit held = held := by
  exact Nat.sub_add_cancel (Nat.min_le_right ..)

def marketRate (rate : Nat) (eligible : Bool) := if eligible then min rate 2 else rate

def merchantPoints (seat holder : Nat) := if seat = holder then 1 else 0

-- specscore:formalizes feature/cities-and-knights#req:points
-- Standard adds up the homes and the awards. This pack adds the rest for every
-- seat that still has a home.
def seatPoints (classic : Bool) (homes : List Nat) (revealed defence seat merchant : Nat) : Nat :=
  let board := (homes.map (Classic.points classic)).sum
  if board = 0 then 0 else board + revealed + defence + merchantPoints seat merchant

theorem noHomeNoPoints (classic : Bool) (revealed defence seat merchant : Nat) :
    seatPoints classic [] revealed defence seat merchant = 0 := rfl

theorem metropolisIsFour : seatPoints true [3] 0 0 1 0 = 4 := by decide

def showPoints : IO Unit := do
  for classic in [false,true] do
    for homes in [[],[1],[2],[3],[1,2,3],[3,3]] do
      for revealed in [0,1,2] do
        for defence in [0,1,6] do
          for merchant in [1,2] do
            IO.println s!"{classic} {homes} {revealed} {defence} {merchant} {seatPoints classic homes revealed defence 1 merchant}"

-- specscore:formalizes feature/cities-and-knights#req:politics-cards
def openEndpoint (degree : Nat) (occupied : Bool) := !occupied && degree == 1

def readyAfterMuster (own ready : Bool) := own || ready

def privateInquiry (point : Bool) := !point

def retreatPossible (sameNetwork vacant : Bool) := sameNetwork && vacant

def seizure (score target held : Nat) : Nat := if target ≥ score then held / 2 else 0

def tribute (score target held : Nat) : Nat := if target > score then min 2 held else 0

def replacement (rank removed stock : Nat) : Bool := rank > 0 && rank ≤ removed && stock < 2

def selectOrdinary (counts : List Nat) (sample : Nat) : Option Nat :=
  match counts with
  | [] => none
  | qty :: rest => if sample < qty then some 0 else (selectOrdinary rest (sample - qty)).map Nat.succ

theorem outOfRange (counts : List Nat) (sample : Nat) (h : counts.sum ≤ sample) :
    selectOrdinary counts sample = none := by
  induction counts generalizing sample with
  | nil => rfl
  | cons qty rest ih =>
    simp only [List.sum_cons] at h
    have hb : ¬sample < qty := by omega
    have hr : rest.sum ≤ sample - qty := by omega
    simp [selectOrdinary, hb, ih _ hr]

-- specscore:formalizes feature/cities-and-knights#req:knights-at-home
structure Knight where
  home : Nat
  rank : Nat
  activated : Bool

def Knight.ready (k : Knight) : Bool := k.home > 0 || k.activated

def strength (army : List Knight) : Nat := ((army.filter Knight.ready).map Knight.rank).sum

-- The attack takes the readiness that grain paid for.
def spend (k : Knight) : Knight := { k with activated := false }

theorem alwaysReadyAtHome (rank home : Nat) (activated : Bool) (h : 0 < home) :
    (spend ⟨home,rank,activated⟩).ready = true := by simp [spend, Knight.ready, h]

theorem inactiveAfterAttack (rank : Nat) (activated : Bool) :
    (spend ⟨0,rank,activated⟩).ready = false := by simp [spend, Knight.ready]

-- Without a knight at home only rank and paid readiness count, never a corner.
theorem outsideStrength (army : List Knight) (h : ∀ k ∈ army, k.home = 0) :
    strength army = ((army.filter Knight.activated).map Knight.rank).sum := by
  have same : army.filter Knight.ready = army.filter Knight.activated := by
    apply List.filter_congr
    intro k member
    simp [Knight.ready, h k member]
  simp [strength, same]

-- specscore:formalizes feature/cities-and-knights#req:defence-progress
def defenders (strengths : List Nat) (threat : Nat) : List Nat :=
  if strengths.sum < threat then []
  else strengths.zipIdx.filterMap (fun (strength, i) =>
    if strength > 0 ∧ strength = strengths.foldl max 0 then some (i+1) else none)

def defencePoint (leaders : List Nat) : Nat :=
  match leaders with
  | [seat] => seat
  | _ => 0

theorem tieGivesNoPoint (a b : Nat) (rest : List Nat) : defencePoint (a :: b :: rest) = 0 := rfl

-- Classic games: a tie without any strength counts too, and six points exist.
def classicDefenders (strengths : List Nat) (threat : Nat) : List Nat :=
  if strengths.sum < threat then []
  else strengths.zipIdx.filterMap (fun (strength, i) =>
    if strength = strengths.foldl max 0 then some (i+1) else none)

def tokenFor (spent : Nat) (leaders : List Nat) : Nat := if spent < 6 then defencePoint leaders else 0

def drawers (leaders : List Nat) : List Nat := if leaders.length < 2 then [] else leaders

theorem nobodyReadyAllDraw : drawers (classicDefenders [0,0,0] 0) = [1,2,3] := by decide

theorem noSeventhToken (leaders : List Nat) (spent : Nat) (h : 6 ≤ spent) : tokenFor spent leaders = 0 := by
  rw [tokenFor, ite_eq_right (by omega)]

theorem drawersGetNoPoint (spent : Nat) (leaders : List Nat) (h : 2 ≤ leaders.length) :
    tokenFor spent leaders = 0 := by
  match leaders, h with
  | a :: b :: rest, _ => simp [tokenFor, tieGivesNoPoint]

def showDefence : IO Unit := do
  for a in [:3] do
    for b in [:3] do
      for c in [:3] do
        for threat in [:4] do
          for spent in [0,5,6] do
            let leaders := classicDefenders [a,b,c] threat
            IO.println s!"{tokenFor spent leaders} {drawers leaders}"

-- Who loses a city, by seat: strength and an ordinary city to lose. A seat
-- with metropolises or settlements only does not count.
def losers (seats : List (Nat × Bool)) (threat : Nat) : List Nat :=
  if threat ≤ (seats.map Prod.fst).sum then []
  else seats.zipIdx.filterMap (fun ((strength, city), i) =>
    if city && seats.all (fun other => !other.2 || strength ≤ other.1) then some (i+1) else none)

theorem equalDefenceHolds (seats : List (Nat × Bool)) :
    losers seats (seats.map Prod.fst).sum = [] := by simp [losers]

theorem oneWeakestLoses (a b threat : Nat) (h : a < b) (attack : a + b < threat) :
    losers [(a,true),(b,true)] threat = [1] := by
  have low : ¬ threat ≤ a + b := by omega
  have ab : a ≤ b := by omega
  have ba : ¬ b ≤ a := by omega
  simp [losers, low, ab, ba, List.zipIdx]

theorem nobodyWithoutCity (a b threat : Nat) : losers [(a,false),(b,false)] threat = [] := by
  simp [losers, List.zipIdx]

def showAttacks : IO Unit := do
  for a in [:3] do
    for b in [:3] do
      for c in [:3] do
        for cityA in [false,true] do
          for cityB in [false,true] do
            for cityC in [false,true] do
              for threat in [3,5,6] do
                IO.println (losers [(a,cityA),(b,cityB),(c,cityC)] threat)

-- The ship: seven steps to an attack, which sends it back to the start. The
-- first attack brings the robber.
def sail (steps : Nat) : Nat × Bool := if steps + 1 < 7 then (steps + 1, false) else (0, true)

def voyage : Nat → Nat × Nat
  | 0 => (0,0)
  | n+1 => let (steps, attacks) := voyage n
    let (next, attack) := sail steps
    (next, attacks + if attack then 1 else 0)

theorem seventhStepAttacks : voyage 6 = (6,0) ∧ voyage 7 = (0,1) ∧ voyage 14 = (0,2) := by decide

theorem shipStaysOnTrack (steps : Nat) : (sail steps).1 < 7 := by
  unfold sail
  split <;> simp <;> omega

-- One threat for each city, with or without a metropolis.
def threat (bases : List Nat) : Nat := (bases.filter fun base => base == 2 || base == 3).length

theorem metropolisCountsOnce (bases : List Nat) : threat (3 :: bases) = threat (2 :: bases) := by
  simp [threat]

def holds (power : Nat) (bases : List Nat) : Bool := threat bases ≤ power

-- One grain readies one own knight outside that is not ready.
def activate (own : Bool) (home grain : Nat) (activated : Bool) : Option Nat :=
  if own && home == 0 && !activated && 0 < grain then some (grain - 1) else none

theorem activationCostsOneGrain (own activated : Bool) (home grain left : Nat)
    (h : activate own home grain activated = some left) : left + 1 = grain := by
  simp [activate] at h
  omega

theorem neverActivateTwice (own : Bool) (home grain : Nat) : activate own home grain true = none := by
  simp [activate]

-- Two pieces of rank one. A promotion frees one.
def canRecruit (basics : Nat) : Bool := basics < 2

theorem recruitKeepsTwo (basics : Nat) (h : canRecruit basics = true) : basics + 1 ≤ 2 := by
  simp [canRecruit] at h
  omega

def showKnights : IO Unit := do
  for steps in [:7] do
    for online in [false,true] do
      for face in [1:7] do
        let (next, attack) := if face > 3 then sail steps else (steps,false)
        IO.println s!"ship {steps} {online} {face} {next} {attack} {online || attack}"
  for a in [:4] do
    for b in [:4] do
      for c in [:4] do
        for power in [1:4] do
          IO.println s!"threat {a} {b} {c} {power} {holds power [a,b,c]}"
  for own in [false,true] do
    for home in [:4] do
      for grain in [:3] do
        for activated in [false,true] do
          IO.println s!"activate {own} {home} {grain} {activated} {((activate own home grain activated).map toString).getD "none"}"
  for basics in [:4] do
    IO.println s!"recruit {basics} {canRecruit basics}"

-- specscore:formalizes feature/cities-and-knights#req:displaced-knights
-- The displaced knight stood at 0. A corner holds nothing, a piece of its owner
-- or a rival piece, home or knight. The roads are the owner's.
inductive Stand where
  | free | own | rival

def Stand.passes : Stand → Bool | .rival => false | _ => true
def Stand.isFree : Stand → Bool | .free => true | _ => false

def reached (corners : List (Nat × Stand)) (roads : List (Nat × Nat)) : Nat → List Nat
  | 0 => [0]
  | n+1 =>
    let before := reached corners roads n
    0 :: (corners.filter fun (v,stand) => stand.passes && (before.contains v ||
      roads.any fun (a,b) => (a == v && before.contains b) || (b == v && before.contains a))).map Prod.fst

def retreats (corners : List (Nat × Stand)) (roads : List (Nat × Nat)) : List Int :=
  let ways := reached corners roads corners.length
  let found := (corners.filter fun (v,stand) => stand.isFree && ways.contains v).map fun (v,_) => (v : Int)
  if found.isEmpty then [-1] else found

theorem alwaysOneChoice (corners : List (Nat × Stand)) (roads : List (Nat × Nat)) :
    retreats corners roads ≠ [] := by
  unfold retreats
  simp only
  split
  · simp
  · rename_i some
    intro none
    rw [none] at some
    exact some rfl

theorem trappedKnightLeaves (two three four : Stand) :
    retreats [(1,.rival),(2,two),(3,three),(4,four)] [(0,1),(1,2),(2,3),(1,4)] = [-1] := by
  cases two <;> cases three <;> cases four <;> decide

theorem noRoadsNoRetreat (one two three four : Stand) :
    retreats [(1,one),(2,two),(3,three),(4,four)] [] = [-1] := by
  cases one <;> cases two <;> cases three <;> cases four <;> decide

-- A ring leads around a rival piece.
theorem ringGoesAround : retreats [(1,.rival),(2,.free),(3,.own),(4,.rival)]
    [(0,1),(1,2),(2,3),(0,3),(3,4)] = [2] := by decide

def showRetreats : IO Unit := do
  let stands := [Stand.free,.own,.rival]
  for net in [[(0,1),(1,2),(2,3),(1,4)], [(0,1),(1,2),(2,3),(0,3),(3,4)], [(0,1),(2,3),(3,4)], []] do
    for one in stands do
      for two in stands do
        for three in stands do
          for four in stands do
            IO.println (retreats [(1,one),(2,two),(3,three),(4,four)] net)

-- specscore:formalizes feature/cities-and-knights#req:lost-cities
-- Settlement pieces on the board and cities on their side, after a city is lost.
def loseCity (classic : Bool) (settlements lost : Nat) : Nat × Nat :=
  if classic && 5 ≤ settlements then (settlements,lost+1) else (settlements+1,lost)

theorem lossKeepsPieces (settlements lost : Nat) (h : settlements ≤ 5) :
    (loseCity true settlements lost).1 ≤ 5 := by
  unfold loseCity
  split <;> simp_all <;> omega

theorem earlierLoss (settlements lost : Nat) : loseCity false settlements lost = (settlements+1,lost) := by
  simp [loseCity]

def showLostCities : IO Unit := do
  for classic in [false,true] do
    for settlements in [:6] do
      for lost in [:4] do
        let after := loseCity classic settlements lost
        IO.println s!"{classic} {settlements} {lost} {after.1} {after.2}"

def timingName : Timing → String
  | .beforeRoll => "before-roll" | .action => "action" | .onDraw => "on-draw"

def disciplineName : Discipline → String
  | .science => "science" | .politics => "politics" | .commerce => "commerce"

def showCatalog : IO Unit := do
  for c in catalog do
    IO.println (String.intercalate "|" [c.id, c.name, disciplineName c.deck, toString c.copies, timingName c.timing])

-- specscore:formalizes feature/cities-and-knights#req:scoped-card-effects
def event (c : Card) : List String :=
  let suffix := if c.timing = .onDraw then "revealed" else "played"
  ["progress." ++ suffix, c.id, "progress.cards." ++ suffix, "1"]

theorem eventCountsOnce (c : Card) : (event c)[3]? = some "1" := by
  rfl

def showCardEvents : IO Unit := do
  for c in catalog do
    IO.println (String.intercalate "|" (event c))

def showConformance : IO Unit := do
  for red in [1:7] do
    for level in [:6] do
      for score in [:2] do
        IO.println s!"eligible {red} {level} {score} {eligible score level red}"
  for held in [:8] do
    for c in [none, some beforeRoll, some action, some onDraw] do
      let (hand, points) := draw held 2 c
      IO.println s!"draw {held} {c.map timingName |>.getD "empty"} {hand} {points} {excess hand}"
  for neighbours in [:5] do
    for stock in [15:21] do
      IO.println s!"supply {neighbours} {stock} {harvest neighbours stock}"
  for rank in [1:4] do
    for stock in [:3] do
      for politics in [:5] do
        for promoted in [false,true] do
          IO.println s!"promotion {rank} {stock} {politics} {promoted} {promotion rank stock politics promoted}"
  for a in [:4] do
    for b in [:3] do
      for c in [:3] do
        for sample in [:a+b+c+1] do
          let selected := (selectOrdinary [a,b,c] sample).getD 9
          IO.println s!"sample {a} {b} {c} {sample} {selected}"
  for a in [:4] do
    for b in [:4] do
      for threat in [:6] do
        let leaders := defenders [a,b] threat
        IO.println s!"defence {a} {b} {threat} {leaders} {defencePoint leaders}"
  for home in [:4] do
    for rank in [1:4] do
      for activated in [false,true] do
        let k : Knight := ⟨home,rank,activated⟩
        IO.println s!"knight {home} {rank} {activated} {k.ready} {strength [k]} {(spend k).ready}"
  for kind in [:7] do
    for pip in [:13] do
      IO.println s!"number {kind} {pip} {eligibleNumbers kind pip}"
  for degree in [:4] do
    for occupied in [false,true] do
      IO.println s!"endpoint {degree} {occupied} {openEndpoint degree occupied}"
  for score in [1:4] do
    for target in [1:4] do
      for held in [:7] do
        IO.println s!"debt {score} {target} {held} {seizure score target held} {tribute score target held}"

end Progress

-- specscore:formalizes feature/cities-and-knights#req:scoped-card-effects
namespace CardTrace
open Lean

private def arr (xs : List Json) : Json := Json.arr xs.toArray
private def xs (x : Json) : List Json := x.getArr?.toOption.getD #[] |>.toList
private def field (x : Json) (key : String) : Json := x.getObjValD key
private def idx (x : Json) (i : Nat) : Json := (x.getArrVal? i).toOption.getD .null
private def nat (x : Json) : Nat := x.getNat?.toOption.getD 0
private def num (x : Json) : Int := x.getInt?.toOption.getD (-1)
private def str (x : Json) : String := x.getStr?.toOption.getD ""
private def ns (x : Json) : List Nat := (xs x).map nat
private def obj := Json.mkObj
private def add (x : Json) (key : String) (value : Json) : Json :=
  obj ((key, value) :: ((x.getObj?.toOption.map (·.toList)).getD []))

-- The fixture contains detached values that actually passed the SDK read gate.
private def evidence (c : Json) (need : String) (seat : Nat := 0) : Json :=
  match (xs (field c "values")).find? (fun row => str (field row "need") == need && nat (field row "seat") == seat) with
  | some row => field row "value"
  | none => .null

private def cityFact (c : Json) (name : String) := evidence c ("public:cities-and-knights." ++ name)
private def choice (c : Json) := evidence c "server:progress-choice"
private def turnFact (c : Json) := evidence c "server:progress-turn"
private def persona (c : Json) (name : String) := nat (field (field c "command") name)
private def roleList (c : Json) := ns (field c "targets")
private def scores (c : Json) := evidence c "public:scores"
private def neighbors (c : Json) (p : Nat) : List Nat :=
  let count := (xs (scores c)).length - 1
  ((List.range count).drop 1).map (fun n => (p-1+n) % count + 1) |>.filter (fun i => nat (idx (scores c) i) > 0)

private def siteOwner (s : Json) := nat (idx s 0)
private def building (s : Json) := nat (idx s 1)
private def army (s : Json) := xs (idx s 2)
private def sites (c : Json) := evidence c "public:sites"
private def roads (c : Json) := xs (evidence c "public:roads")
private def ownAt (c : Json) (p v : Nat) := siteOwner (idx (sites c) v) == p
private def units (c : Json) (p : Nat) : List (Nat × Nat × Nat) :=
  (xs (sites c)).zipIdx.flatMap fun (s,v) =>
    if siteOwner s = p then (army s).map (fun u => (v, nat (idx u 0), nat (idx u 1))) else []
private def vertices (c : Json) := List.range (xs (sites c)).length
private def place (c : Json) (p tile : Nat) : Bool :=
  (ns (idx (cityFact c "corners") tile)).any (fun v => ownAt c p v && building (idx (sites c) v) > 0)
private def ends (r : Json) := [nat (idx r 0), nat (idx r 1)]
private def links (c : Json) (p : Nat) := (roads c).filter (fun r => nat (idx r 2) == p)
private def near (c : Json) (p v : Nat) := (links c p).any (fun r => (ends r).contains v)
private def reachable (c : Json) (p start : Nat) : List Nat :=
  let advance := fun visited => (vertices c).filter fun v =>
    visited.contains v || ((siteOwner (idx (sites c) v) == 0 || ownAt c p v) &&
      (links c p).any (fun r => (ends r).contains v && (ends r).any visited.contains))
  (List.range (vertices c).length).foldl (fun visited _ => advance visited) [start]

private def move (name : String) (data : List Json := []) := arr (("progress-" ++ name : String) :: data)
private def pass := move "pass"
private def options (choices : List Json) := obj [("menu", arr choices)]
private def choiceOrPass (choices : List Json) := if choices.isEmpty then [pass] else choices
private def optional (choices : List Json) := options (pass :: choices)
private def pickOrdinary (phase : String) (hand : List Nat) (showCount : Bool) : List Json :=
  hand.zipIdx.filterMap fun (count,k) => if count = 0 then none else
    some (move phase (if showCount then [k,count] else [k]))
private def focusedHand (c : Json) (scope : String) (seat : Nat) : List Nat :=
  ns (evidence c (scope ++ ":resources") seat) ++ ns (evidence c (scope ++ ":commodities") seat)

private def harborOffers (c : Json) (actor : Nat) (sent : Option Nat := none) : List Json :=
  let hand := evidence c "actor:resources" actor
  let resources := (ns (cityFact c "kinds")).filter fun k => k < 6 && nat (idx hand k) > (if sent = some k then 1 else 0)
  ((neighbors c actor).filter (fun p => !(ns (turnFact c)).contains p)).flatMap fun (p : Nat) =>
    resources.map (fun (k : Nat) => move "offer" [p,k])

private def menu (c : Json) (phase : String) (p : Nat) : Except String Json := do
  let target := (roleList c).headD 0
  let kinds := ns (cityFact c "kinds")
  let state := sites c
  let owed := nat (field c "responder")
  let phaseResult := match phase with
  | "white" | "red" => options ((List.range 6).map (fun i => move "die" [(i+1 : Nat)]))
  | "wall" =>
    let walls := cityFact c "walls"
    let used := (ns walls).count p
    optional ((vertices c).filterMap fun v =>
      if idx walls v == (0 : Json) && Progress.freeWall (ownAt c p v) (building (idx state v)) used then
        some (move "wall" [v]) else none)
  | "number-first" | "number-second" =>
    let first := nat (choice c)
    let terrain := evidence c "public:terrain"
    optional ((xs terrain).zipIdx.filterMap fun (tile,i) =>
      if idx tile 0 != ((-1 : Int) : Json) && Progress.eligibleNumbers (nat (idx tile 0)) (nat (idx tile 1)) &&
        (phase == "number-first" || idx tile 1 != idx (idx terrain first) 1) then some (move "number" [i]) else none)
  | "road" =>
    let stock := nat (idx (evidence c "public:piece-stock") p)
    let connected := fun v => ownAt c p v || (siteOwner (idx state v) == 0 && near c p v)
    optional ((xs (cityFact c "edges")).filterMap fun edge =>
      let a := nat (idx edge 0)
      let b := nat (idx edge 1)
      if Progress.legalRoad (!(roads c).any (fun r => ends r == [a,b])) (connected a) (connected b) (stock > 0)
        then some (move "build" [a,b]) else none)
  | "promote" =>
    let squad := units c p
    let politics := nat (idx (idx (cityFact c "levels") p) 1)
    optional (squad.filterMap fun (v,id,rank) =>
      let used := (squad.filter (fun u => u.2.2 == rank+1)).length
      if Progress.promotion rank used politics ((ns (turnFact c)).contains id) then some (move "promote" [v,id]) else none)
  | "harbor" => optional (harborOffers c p)
  | "harbor-reply" =>
    options (choiceOrPass ((ns (evidence c "responder:commodities" owed)).zipIdx.filterMap fun (n,k) =>
      if n > 0 then some (move "reply" [(k+6 : Nat), choice c]) else none))
  | "audit-seat" | "inquiry-seat" | "pledge-seat" =>
    optional ((neighbors c p).filterMap fun other =>
      if (phase != "audit-seat" || Progress.higher (nat (idx (scores c) p)) (nat (idx (scores c) other))) &&
        (phase != "pledge-seat" || !(units c other).isEmpty) then some (move "seat" [other]) else none)
  | "audit-take" => options (choiceOrPass (pickOrdinary "take" (focusedHand c "target" target) true))
  | "merchant" =>
    optional ((xs (evidence c "public:terrain")).zipIdx.filterMap fun (tile,i) =>
      if num (idx tile 0) >= 0 && place c p i then some (move "merchant" [i]) else none)
  | "fleet" | "resource" | "commodity" =>
    optional ((kinds.filter (fun k => phase == "fleet" || (decide (k < 6)) == (phase == "resource"))).map (fun (k : Nat) => move "kind" [k]))
  | "remove-road" =>
    optional ((roads c).filterMap fun r =>
      let owner := nat (idx r 2)
      let roadEnds := ends r
      if roadEnds.any (fun v => Progress.openEndpoint ((links c owner).filter (fun edge => (ends edge).contains v)).length
        (ownAt c owner v && (building (idx state v) > 0 || !(army (idx state v)).isEmpty))) then
        some (move "remove" (roadEnds.map (fun (n : Nat) => (n : Json)))) else none)
  | "inquiry" =>
    let cards := (xs (evidence c "target:progress-hand" target)).map str
    let ids : List String := cards.foldl (fun acc id => if acc.contains id then acc else acc ++ [id]) []
    optional (ids.map (fun (id : String) => move "take-card" [id, cards.count id]))
  | "intrigue" =>
    optional ((neighbors c p).flatMap fun other => (units c other).filterMap fun (v,id,_) =>
      if near c p v then some (move "displace" [v,id]) else none)
  | "retreat" =>
    let start := nat (idx (choice c) 0)
    let vacant := (reachable c p start).filter (fun v => v != start && siteOwner (idx state v) == 0)
    options (if vacant.isEmpty then [move "retreat" [(-1 : Int)]] else vacant.map (fun (v : Nat) => move "retreat" [v]))
  | "seizure" | "tribute" => options (pickOrdinary "give" (focusedHand c "responder" owed) false)
  | "robber-levy" =>
    let robberTile := evidence c "public:cities-and-knights.robber"
    options (((List.range (xs (cityFact c "corners")).length).filter (fun (tile : Nat) => (tile : Json) != robberTile)).map (fun (i : Nat) => move "robber" [i]))
  | "robber-draw" => options [move "draw"]
  | "pledge-take" => options ((units c p).map (fun (v,id,_) => move "knight" [v,id]))
  | "pledge-replace" =>
    let cap := nat (idx (choice c) 0)
    let slots := (vertices c).filter (fun v => siteOwner (idx state v) == 0 && near c p v)
    let ranks := ((List.range cap).map Nat.succ).filter (fun r =>
      Progress.replacement r cap ((units c p).filter (fun u => u.2.2 == r)).length)
    optional (slots.flatMap (fun (v : Nat) => ranks.map (fun (r : Nat) => move "replace" [v,r])))
  | _ => .null
  if phaseResult == .null then throw ("unknown model menu " ++ phase) else pure phaseResult

private def pending (phase : String) (p : Nat) (data : Json := .null) := arr [phase,p,data]
private def next (phase : String) (p : Nat) (data : Json := .null) := obj [("next", pending phase p data)]
private def effects (ops : List (List Json)) := obj [("effects", arr (ops.map arr))]
private def schedule (ops : List (List Json)) (step : Json) := add (effects ops) "next" step
private def repeatPhase (phase : String) (p left : Nat) (allowed : Bool := true) :=
  if left > 1 && allowed then pending phase p (left-1 : Nat) else .null
private def debit (fromSeat toSeat : Nat) (resource : Json) (charges : Nat := 1) : List Json :=
  ["transfer",fromSeat,toSeat,resource,charges]

private def exchange (actor responder : Nat) (resource commodity : Json) (funded : Bool) : List (List Json) :=
  if funded then [debit actor responder resource, debit responder actor commodity] else []

theorem emptyBarterTransfersNothing (actor responder : Nat) (resource commodity : Json) :
    exchange actor responder resource commodity false = [] := rfl

theorem fullBarterTransfersBoth (actor responder : Nat) (resource commodity : Json) :
    exchange actor responder resource commodity true =
      ([["transfer",actor,responder,resource,1],["transfer",responder,actor,commodity,1]] : List (List Json)) := rfl

private def start (c : Json) (id : String) (p : Nat) : Json :=
  match id with
  | "dialwright" => next "white" p
  | "hoistwright" => effects [["modifier","crane",1]]
  | "bastion-works" => next "wall" p
  | "contour-survey" => next "number-first" p
  | "catchment" | "quarry-charter" =>
    let kind := if id == "catchment" then 4 else 1
    let count := ((xs (evidence c "public:terrain")).zipIdx.filter (fun (t,i) => nat (idx t 0) == kind && place c p i)).length
    effects [["gain",p,kind,(min (count*2) (nat (evidence c "server:resource-supply")) : Nat)]]
  | "ward-clinic" => effects [["modifier","clinic",arr [arr [1,2],arr [4,1]]]]
  | "paver-crews" => next "road" p 2
  | "forge-tutors" => next "promote" p 2
  | "right-of-way" => next "remove-road" p
  | "mustering-call" => effects (((units c p).filter (fun (v,_,_) => building (idx (sites c) v) == 0)).map (fun (_,kid,_) => ["ready",kid]))
  | "quiet-inquiry" => next "inquiry-seat" p
  | "border-writ" => next "intrigue" p
  | "seizure-order" | "tribute-feast" =>
    let seizure := id == "seizure-order"
    let phase := if seizure then "seizure" else "tribute"
    let debt := if seizure then Progress.seizure else Progress.tribute
    let sum := cityFact c "hand-totals"
    obj [("queue", arr ((neighbors c p).filterMap fun q =>
      let amount := debt (nat (idx (scores c) p)) (nat (idx (scores c) q)) (nat (idx sum q))
      if amount > 0 then some (pending phase q amount) else none))]
  | "roving-levy" => next "robber-levy" p
  | "pledge-levy" => next "pledge-seat" p
  | "quayside-barter" => next "harbor" p
  | "tithe-audit" => next "audit-seat" p
  | "market-steward" => next "merchant" p
  | "convoy-license" => next "fleet" p
  | "bulk-requisition" => next "resource" p
  | "guild-requisition" => next "commodity" p
  | _ => .null

private def resolve (c : Json) (phase : String) (actor p : Nat) : Json :=
  let selected := field (field c "command") "move"
  let a := idx selected 1
  let b := idx selected 2
  let info := choice c
  let left := nat info
  if (selected == pass && phase != "harbor-reply") || (selected == move "later" && phase == "harbor") then obj [] else
  match phase with
  | "white" => next "red" p a
  | "red" => effects [["dice",info,a]]
  | "wall" => effects [["wall",a,p]]
  | "number-first" => next "number-second" p a
  | "number-second" => effects [["number",info,a]]
  | "road" | "promote" => schedule [[phase,p,a,b]] (repeatPhase phase p left)
  | "harbor" => schedule [["harbor-used",a]] (pending "harbor-reply" (nat a) b)
  | "harbor-reply" =>
    let accepted := selected != pass
    let charges := exchange actor p info a accepted
    let again := harborOffers c actor (if accepted then some (nat info) else none)
    schedule charges (if again.isEmpty then .null else pending "harbor" actor)
  | "audit-seat" => next "audit-take" p (arr [a,2])
  | "audit-take" =>
    let rival := nat (idx info 0)
    let due := nat (idx info 1)
    let total := nat (idx (cityFact c "hand-totals") rival)
    schedule [debit rival p a] (if due > 1 && total > 1 then pending phase p (arr [rival,(due-1 : Nat)]) else .null)
  | "merchant" => effects [["merchant",a,p]]
  | "fleet" => effects [["fleet",a]]
  | "resource" | "commodity" =>
    let need := if phase == "resource" then "resource" else "commodity"
    let count := if phase == "resource" then 2 else 1
    effects ((roleList c).map (fun q => debit q p a (Progress.levy count (nat (evidence c ("target:" ++ need ++ "-count") q)))))
  | "remove-road" =>
    let r := ((roads c).find? fun r => ends r == [nat a,nat b]).getD .null
    let owner := nat (idx r 2)
    schedule [["remove-road",a,b,owner]] (if owner == p then pending "road" p 1 else .null)
  | "inquiry-seat" => next "inquiry" p a
  | "inquiry" => effects [["take-progress",info,p,a]]
  | "intrigue" =>
    let site := idx (sites c) (nat a)
    let owner := siteOwner site
    let knight := ((army site).find? (fun row => idx row 0 == b)).getD .null
    schedule [["withdraw",owner,a,b]] (pending "retreat" owner (arr [a,knight]))
  | "retreat" => effects [["retreat",p,a,idx info 1]]
  | "seizure" | "tribute" => schedule [debit p (if phase == "tribute" then actor else 0) a] (repeatPhase phase p left)
  | "robber-levy" =>
    let total := cityFact c "hand-totals"
    let caught := (neighbors c p).filter (fun q => place c q (nat a) && nat (idx total q) > 0)
    schedule [["robber",a,arr (caught.map (idx total))]] (pending "robber-draw" p (arr (caught.map (fun (q : Nat) => (q : Json)))))
  | "robber-draw" =>
    let beforeState := field c "before"
    let samples := idx (field c "step") 1
    effects ((roleList c).zipIdx.map (fun (q,i) =>
      let hand := ns (idx (field beforeState "bank") q) ++ ns (idx (field beforeState "goods") q)
      let kind := (Progress.selectOrdinary hand (nat (idx samples i))).getD 9
      debit q p kind))
  | "pledge-seat" => next "pledge-take" (nat a)
  | "pledge-take" =>
    let member := ((units c p).find? (fun (_,id,_) => id == nat b)).getD (0,0,0)
    let ready := (field (evidence c "public:knight-readiness") (toString (nat b))).getBool?.toOption.getD false
    schedule [["withdraw",p,a,b],["disband",b]] (pending "pledge-replace" actor (arr [member.2.2,ready]))
  | "pledge-replace" => effects [["replace",p,a,b,idx info 1]]
  | _ => .null

private def model (c : Json) : Except String Json := do
  let id := str (field c "card")
  let phase := str (field c "phase")
  let actor := persona c "actor"
  let seat := persona c "seat"
  let some card := Progress.catalog.find? (fun card => card.id == id) | throw "unknown modeled card"
  let payload := arr (((Progress.event card).take 3).map Json.str ++ [1])
  let responder := if seat == actor then 0 else seat
  if nat (field c "actor") != actor || nat (field c "responder") != responder || actor == 0 || seat == 0 then
    throw "incorrect modeled command custody"
  if phase == "draw" then
    if card.timing == .onDraw then return obj [("point", 1), ("event", payload)] else throw "card is not a reveal"
  if phase == "play" then
    let state := field c "before"
    let held := (xs (idx (field (field state "progress") "hands") actor)).any (fun i => str i == id)
    let beforeRoll := (field state "before").getBool?.toOption.getD false
    let rolled := nat (field state "die") > 0
    if !Progress.playable held beforeRoll rolled card.timing ||
      (id == "roving-levy" && ((field state "robberOnline").getBool?.toOption.getD false) == false) then
      throw "progress card unavailable"
    let options := start c id actor
    if options == .null then throw "unknown modeled play"
    return add options "event" payload
  if phase.endsWith "-menu" then
    return ← menu c ((phase.dropEnd 5).toString) seat
  let state := field c "before"
  let supplied := xs (idx (field c "step") 1)
  let bounds := ns (field state "progressRandom")
  if supplied.length != bounds.length || (supplied.zip bounds).any (fun (value, limit) => num value < 0 || nat value >= limit) then
    throw "invalid progress entropy"
  let published := xs (field state "menu")
  let selected := field (field c "command") "move"
  if !published.contains selected then throw "stale or invalid progress decision"
  let plan := resolve c phase actor seat
  if plan == .null then throw "unknown modeled choice" else return plan

def run (path : String) : IO Unit := do
  let raw ← IO.FS.readFile path
  let input ← IO.ofExcept (Json.parse raw)
  let result := (xs input).map fun c =>
    let outcome := match model c with
      | .ok value => value
      | .error reason => obj [("refused", reason)]
    arr [field c "name", outcome]
  let prices := (Progress.clinicPrice [0,3,0,1,2,0] true).map (fun (n : Nat) => (n : Json))
  let defenders := (Progress.defenders [2,2,0] 3).map (fun (n : Nat) => (n : Json))
  IO.println (obj [("cases", arr result), ("clinic", arr prices), ("defence", arr defenders)]).compress

end CardTrace

def main (args : List String) : IO Unit := do
  if let ["progress-traces", path] := args then
    return ← CardTrace.run path
  if args == ["points"] then
    return ← Progress.showPoints
  if args == ["progress-events"] then
    return ← Progress.showCardEvents
  if args == ["progress-catalog"] then
    return ← Progress.showCatalog
  if args == ["knights"] then
    return ← Progress.showKnights
  if args == ["defence"] then
    return ← Progress.showDefence
  if args == ["discounts"] then
    return ← Progress.showDiscounts
  if args == ["attacks"] then
    return ← Progress.showAttacks
  if args == ["retreats"] then
    return ← Progress.showRetreats
  if args == ["lost-cities"] then
    return ← Progress.showLostCities
  if args == ["progress"] then
    return ← Progress.showConformance
  if args == ["classic"] then
    return ← Classic.showRules
  if args == ["classic-turns"] then
    return ← Classic.showTurns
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
