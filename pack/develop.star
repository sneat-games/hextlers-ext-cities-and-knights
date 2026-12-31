# specscore:implements feature/cities-and-knights#req:develop
# Input is a controlled site and proposed transition, never a live board.
NEXT = {
    "vacant": "1",
    "1": "2",
    "2": "3",
    "settlement": "city",
    "city": "metropolis",
}

def propose(before, after, owner):
    if owner != "own":
        return "own-site-required"
    if NEXT.get(before) != after:
        return "invalid-step"
    return "developed"

# specscore:implements feature/cities-and-knights#req:guilds
# Science / paper, Politics / coin and Trade / cloth. Standard serialises
# this policy for the interface so prices and benefits have one source.
CITY_RULES = {
    "price": [1, 2, 3, 4, 5],
    "reward": [[1, 1], [0, 2], [3, 0]],
    "unlock": 2,
}

# specscore:implements feature/cities-and-knights#req:metropolis
# Classic games pay nothing for an improvement by default and sell no metropolis.
# No track has a level six, so the old paid upgrade stays locked.
CLASSIC_CITY_RULES = {
    "price": [1, 2, 3, 4, 5],
    "reward": [[0, 0], [0, 0], [0, 0]],
    "unlock": 6,
}
TITLE_LEVEL = 4
LAST_LEVEL = 5
ABILITY_LEVEL = 3

# Standard sets this switch before city_setup. Older games lack it.
def classic(s):
    return s.get("classic", False)

def improvement_rewards(classic_game, bonus):
    return CITY_RULES["reward"] if bonus or not classic_game else CLASSIC_CITY_RULES["reward"]

# "keep" and "none" leave the metropolis where it is. "claim" places it.
def title_result(target, holds, holder_level, free):
    if target < TITLE_LEVEL:
        return "none"
    if holds:
        return "keep"
    if not free:
        return "blocked"
    if not holder_level or (target == LAST_LEVEL and holder_level < LAST_LEVEL):
        return "claim"
    return "none"

def title_holder(s, track):
    site = s["metropolises"][track]
    return s["sites"][site][0] if site >= 0 else 0

def title_hosts(s, p):
    return [i for i, (owner, base, _) in enumerate(s["sites"]) if owner == p and base == 2]

def improvement_title(s, track, target):
    p, holder = s["p"], title_holder(s, track)
    return title_result(target, holder == p, s["levels"][holder][track] if holder else 0, bool(title_hosts(s, p)))

def place_title(s, track, site):
    before = s["metropolises"][track]
    if before >= 0:
        s["sites"][before][1] = 2
    s["sites"][site][1], s["metropolises"][track] = 3, site

# Standard's six resource slots are wood, stone, brick, iron, grain, wool.
# Guild -1 means no commodity. Only terrain -1 (desert) pays nothing.
TERRAIN_GUILDS = {-1: -1, 0: 0, 1: 1, 2: -1, 3: -1, 4: -1, 5: 2}

def city_setup(s):
    s["walls"] = [0]*len(s["sites"])
    if "cost" in s:
        s["cost"]["wall"] = WALL_PRICE[:]
    s["cityRules"] = CITY_RULES
    if classic(s):
        # The host can keep the rewards with the start option for bonus cards.
        s["cityRules"] = dict(CLASSIC_CITY_RULES, reward=improvement_rewards(True, s.get("bonusCards", False)))
        s["metropolises"] = [-1, -1, -1]
    s["goods"] = [[]] + [[0, 0, 0] for _ in s["bank"][1:]]
    s["levels"] = [[]] + [[0, 0, 0] for _ in s["bank"][1:]]
    if len(s["bank"][1]) == 6 and s.get("terrain"):
        s["guilds"] = [TERRAIN_GUILDS[tile[0]] for tile in s["terrain"]]
    else:
        # Older boards and fixtures assigned guilds by tile position.
        s["guilds"] = [2 if i % 3 == 1 else i % 2 for i in range(len(s["tiles"]))]

def city_produce(s, i):
    # Standard pays the first resource. Only pay the city's bonus here.
    if s.get("terrain") and s["terrain"][i][0] == -1:
        return
    guild = s["guilds"][i]
    for corner in s["tiles"][i]:
        owner, base, _ = s["sites"][corner]
        if base in (2, 3):
            if guild == -1:
                s["bank"][owner][s["terrain"][i][0]] += 1
            else:
                s["goods"][owner][guild] += 1

# specscore:implements feature/cities-and-knights#req:events
def city_event(s, red, event):
    for face in (red, event):
        if type(face) != "int" or face < 1 or face > 6:
            fail("invalid city die")
    s["awards"] = []
    if event > 3:
        return
    # Each player has one slot for Emergency Timber. Improvements persist
    # through a siege, so only elimination disqualifies an otherwise eligible seat.
    n = len(s["score"]) - 1
    for offset in range(n):
        seat = (s["p"] - 1 + offset) % n + 1
        level = s["levels"][seat][event - 1]
        if s["score"][seat] > 0 and s["cards"][seat] == 0 and level > 0 and level <= 5 and red <= level + 1:
            s["cards"][seat] = 1
            s["awards"].append(seat)

# specscore:implements feature/cities-and-knights#req:walls
WALL_PRICE = [0,0,2,0,0,0]

def wall_count(s, p):
    return len([owner for owner in s["walls"] if owner == p])

def city_limit(s, p):
    return 7 + 2 * wall_count(s,p)

def city_reconcile(s):
    for i, (owner,base,_) in enumerate(s["sites"]):
        if s["walls"][i] != owner or base not in (2,3):
            s["walls"][i] = 0
    if classic(s):
        s["metropolises"] = [v if v >= 0 and s["sites"][v][1] == 3 else -1 for v in s["metropolises"]]

def can_wall(s, i):
    p = s["p"]
    if type(i) != "int" or i < 0 or i >= len(s["sites"]):
        return False
    return wall_site(s, i) and s["bank"][p][2] >= WALL_PRICE[2]

def wall_site(s, i):
    owner, base, _ = s["sites"][i]
    return owner == s["p"] and base in (2, 3) and not s["walls"][i] and wall_count(s, s["p"]) < 3

# specscore:implements feature/cities-and-knights#req:improvements
def city_offers(s):
    p = s["p"]
    levels = s["levels"][p]
    moves = []
    for j, level in enumerate(levels):
        if level < len(s["cityRules"]["price"]):
            result = improvement_title(s, j, level + 1) if classic(s) else "none"
            if result == "claim":
                # The buyer names the city that receives the metropolis.
                moves.extend([["improve", j, level + 1, v] for v in title_hosts(s, p)])
            elif result != "blocked":
                moves.append(["improve", j, level + 1])
    moves.extend([["wall", i] for i in range(len(s["sites"])) if can_wall(s,i)])
    if "progress" in s and s["bank"][p][4] > 0:
        moves.extend([["activate", v, kid] for v, kid, _ in progress_units(s, p) if not knight_ready(s, v, kid)])
    return moves

def improvement_price(s, target):
    return max(0, s["cityRules"]["price"][target - 1] - min(1, s.get("progress", {}).get("crane", 0)))

def city_permit(s, m):
    if not m:
        return False
    p = s["p"]
    if m[0] == "wall":
        return len(m) == 2 and can_wall(s,m[1])
    if m[0] == "activate":
        return ("progress" in s and len(m) == 3 and type(m[1]) == "int" and type(m[2]) == "int" and
                s["bank"][p][4] > 0 and
                any([v == m[1] and kid == m[2] and not knight_ready(s, v, kid) for v, kid, _ in progress_units(s, p)]))
    if "progress" in s and m[0] == "promote":
        return len(m) == 3 and progress_promote(s, p, m[1], m[2])
    if "progress" in s and m[0] == "recruit":
        return len([rank for _, _, rank in progress_units(s, p) if rank == 1]) < 2
    if m[0] == "metropolis":
        return not classic(s) and max(s["levels"][s["p"]]) >= s["cityRules"]["unlock"]
    if m[0] != "improve":
        return True
    if len(m) not in ((3, 4) if classic(s) else (3,)) or any([type(n) != "int" for n in m[1:]]):
        return False
    p, j, target = s["p"], m[1], m[2]
    prices = s["cityRules"]["price"]
    if j < 0 or j >= 3 or target < 1 or target > len(prices):
        return False
    if target != s["levels"][p][j] + 1 or s["goods"][p][j] < improvement_price(s, target):
        return False
    if classic(s):
        result = improvement_title(s, j, target)
        if result == "blocked" or (result == "claim") != (len(m) == 4) or (len(m) == 4 and m[3] not in title_hosts(s, p)):
            return False
    return any([owner == p and base in (2, 3) for owner, base, _ in s["sites"]])

def city_apply(s, m):
    if m and m[0] == "activate":
        if not city_permit(s, m):
            fail("invalid knight activation")
        s["bank"][s["p"]][4] -= 1
        s["progress"]["active"][str(m[2])] = True
        return
    if m and m[0] == "wall":
        if not city_permit(s,m):
            fail("invalid wall")
        s["bank"][s["p"]][2] -= WALL_PRICE[2]
        s["walls"][m[1]] = s["p"]
        return
    if not m or m[0] != "improve" or not city_permit(s, m):
        fail("invalid improvement")
    p, j, target = s["p"], m[1], m[2]
    rules = s["cityRules"]
    s["goods"][p][j] -= improvement_price(s, target)
    if "progress" in s:
        # One purchase uses one card. Released games never held a second.
        s["progress"]["crane"] = max(0, s["progress"]["crane"] - 1)
    s["levels"][p][j] = target
    if len(m) == 4:
        place_title(s, j, m[3])
    for i, amount in enumerate(rules["reward"][j]):
        s["bank"][p][i] += min(amount, progress_supply_left(s, i)) if classic(s) else amount

# specscore:implements feature/cities-and-knights#req:progress-decks
PROGRESS_DECKS = ["science", "politics", "commerce"]
PROGRESS_CATALOG = [
    ["dialwright", "Dialwright", "science", 2, "before-roll"],
    ["hoistwright", "Hoistwright", "science", 2, "action"],
    ["bastion-works", "Bastion Works", "science", 1, "action"],
    ["contour-survey", "Contour Survey", "science", 2, "action"],
    ["catchment", "Catchment", "science", 2, "action"],
    ["ward-clinic", "Ward Clinic", "science", 2, "action"],
    ["quarry-charter", "Quarry Charter", "science", 2, "action"],
    ["paver-crews", "Paver Crews", "science", 2, "action"],
    ["forge-tutors", "Forge Tutors", "science", 2, "action"],
    ["public-archive", "Public Archive", "science", 1, "on-draw"],
    ["right-of-way", "Right of Way", "politics", 2, "action"],
    ["mustering-call", "Mustering Call", "politics", 2, "action"],
    ["quiet-inquiry", "Quiet Inquiry", "politics", 3, "action"],
    ["border-writ", "Border Writ", "politics", 2, "action"],
    ["seizure-order", "Seizure Order", "politics", 2, "action"],
    ["roving-levy", "Roving Levy", "politics", 2, "action"],
    ["pledge-levy", "Pledge Levy", "politics", 2, "action"],
    ["civic-charter", "Civic Charter", "politics", 1, "on-draw"],
    ["tribute-feast", "Tribute Feast", "politics", 2, "action"],
    ["quayside-barter", "Quayside Barter", "commerce", 2, "action"],
    ["tithe-audit", "Tithe Audit", "commerce", 2, "action"],
    ["market-steward", "Market Steward", "commerce", 6, "action"],
    ["convoy-license", "Convoy License", "commerce", 2, "action"],
    ["bulk-requisition", "Bulk Requisition", "commerce", 4, "action"],
    ["guild-requisition", "Guild Requisition", "commerce", 2, "action"],
]
PROGRESS_BY_ID = {card[0]: card for card in PROGRESS_CATALOG}
PROGRESS_TYPES = [[card[0] for card in PROGRESS_CATALOG if card[2] == deck] for deck in PROGRESS_DECKS]
PROGRESS_CAP = 4
PROGRESS_SUPPLY = 19
DEFENCE_TOKENS = 6
SETTLEMENT_PIECES = 5
COMMODITY_SUPPLY = 12


def progress_deck(card):
    return PROGRESS_DECKS.index(PROGRESS_BY_ID[card][2])


def progress_seats(s, start):
    n = len(s["score"]) - 1
    return [(start - 1 + offset) % n + 1 for offset in range(n)]


def progress_init(s, permutations):
    if type(permutations) != "list" or len(permutations) != len(PROGRESS_DECKS):
        fail("invalid progress deck setup")
    decks = []
    for kinds, indexes in zip(PROGRESS_TYPES, permutations):
        stack = [i for i, card in enumerate(kinds) for _ in range(PROGRESS_BY_ID[card][3])]
        if (len(stack) != 18 or type(indexes) != "list" or len(indexes) != len(stack) or
            any([type(i) != "int" or i < 0 or i >= len(stack) for i in indexes]) or
            len({i: True for i in indexes}) != len(stack)):
            fail("invalid progress deck permutation")
        decks.append([stack[i] for i in indexes])
    n = len(s["score"])
    s["progress"] = {
        "decks": decks,
        "hands": [[] for _ in range(n)],
        "owner": s["p"],
        "pending": None,
        "queue": [],
        "dice": [],
        "crane": 0,
        "clinic": [],
        "fleet": [],
        "harborUsed": [],
        "promoted": [],
        "active": {},
        "defence": [0] * n,
    }
    s["cards"], s["revealed"] = [0] * n, [[] for _ in range(n)]
    s["progressPhase"], s["progressPlayed"] = "", ""
    s["merchant"], s["merchantSeat"], s["robber"], s["barbarians"] = -1, 0, -1, 0
    s["robberOnline"] = False


def progress_recycle(s, seat, card):
    progress = s["progress"]
    hand = progress["hands"][seat]
    if card not in hand:
        fail("card not held")
    hand.remove(card)
    deck = progress_deck(card)
    progress["decks"][deck].append(PROGRESS_TYPES[deck].index(card))
    s["cards"][seat] = len(hand)


def progress_draw(s, seat, deck, runner=None):
    stack = s["progress"]["decks"][deck]
    if not stack:
        return False
    card = PROGRESS_TYPES[deck][stack.pop(0)]
    if PROGRESS_BY_ID[card][4] == "on-draw":
        result = progress_run_card(s, card, "draw", None, [], runner, seat)
        if result != {"point":1, "event":progress_event(card, "revealed")}:
            fail("invalid revealed card effect")
        s["revealed"][seat].append(card)
    else:
        s["progress"]["hands"][seat].append(card)
        s["cards"][seat] += 1
    s["awards"].append(seat)
    return True


def progress_eligible(score, level, red):
    return score > 0 and 1 <= level and level <= 5 and 1 <= red and red <= level + 1


def progress_plays(s, timing):
    hand = s["progress"]["hands"][s["p"]]
    # Finish the offers of one barter before the next copy starts over.
    return [["progress-play", card] for card in {card: True for card in hand}
            if PROGRESS_BY_ID[card][4] == timing and (card != "roving-levy" or s["robberOnline"]) and
            (card != "quayside-barter" or not barter_pending(s))]


# Classic games let the player make the remaining offers later in the turn.
# An opponent who left the game no longer counts.
def barter_pending(s):
    state = s["progress"]
    return (state.get("barterOpen", False) and
            any([seat not in state["harborUsed"] for seat in progress_opponents(s, s["p"])]))


def barter_open(s):
    return barter_pending(s) and any(s["bank"][s["p"]])


def progress_begin(s):
    s["progress"]["owner"] = s["p"]
    s["progressPlayed"] = ""
    s["before"], s["menu"] = True, [["wait"]] + progress_plays(s, "before-roll")


def progress_pending(s, phase, seat, data):
    s["p"], s["progressPhase"] = seat, phase
    s["progress"]["pending"] = data
    s["menu"] = []


def progress_resume(s, runner=None):
    state = s["progress"]
    s["p"], s["progressPhase"], s["menu"] = state["owner"], "", []
    state["pending"] = None
    if "progressRandom" in s:
        s.pop("progressRandom")
    # Each entry represents at most one seat in this roll or effect.
    for _ in range(len(state["queue"])):
        phase, p, data = state["queue"].pop(0)
        if phase == "draw":
            progress_draw(s, p, data, runner)
            if p != state["owner"] and s["cards"][p] > PROGRESS_CAP:
                progress_pending(s, "discard", p, None)
                return
        else:
            progress_pending(s, phase, p, data)
            return


def progress_end(s):
    state = s["progress"]
    p = state["owner"]
    if s["p"] != p:
        fail("cannot end during another decision")
    if s["cards"][p] > PROGRESS_CAP:
        progress_pending(s, "discard", p, None)
        return
    state["crane"], state["clinic"] = 0, []
    state["fleet"], state["harborUsed"], state["promoted"], state["dice"] = [], [], [], []
    state.pop("barterOpen", None)


# A metropolis is worth two points more than its city. Standard already
# counts the site as three.
def title_points(classic_game, base):
    return int(classic_game and base == 3)


def progress_score(s):
    state = s["progress"]
    for owner, base, _ in s["sites"]:
        s["score"][owner] += title_points(classic(s), base)
    for seat in range(1, len(s["score"])):
        if s["score"][seat] > 0:
            s["score"][seat] += len(s["revealed"][seat]) + state["defence"][seat] + int(s["merchantSeat"] == seat)


def progress_eliminate(s, seat):
    for card in s["progress"]["hands"][seat][:]:
        progress_recycle(s, seat, card)
    if s["merchantSeat"] == seat:
        s["merchant"], s["merchantSeat"] = -1, 0


def progress_wallet(s, p):
    return s["bank"][p] + s["goods"][p]


def progress_adjust(s, p, kind, amount):
    if kind < 6:
        s["bank"][p][kind] += amount
    else:
        s["goods"][p][kind - 6] += amount


def progress_transfer(s, src, dst, kind, amount):
    if type(kind) != "int" or kind < 0 or kind >= 9 or type(amount) != "int" or amount < 0:
        fail("invalid card transfer")
    if amount > progress_wallet(s, src)[kind]:
        fail("insufficient cards")
    progress_adjust(s, src, kind, -amount)
    if dst:
        progress_adjust(s, dst, kind, amount)


def progress_opponents(s, p):
    return [seat for seat in progress_seats(s, p)[1:] if s["score"][seat] > 0]


def progress_touches(s, tile, p):
    return any([s["sites"][v][0] == p and s["sites"][v][1] > 0 for v in s["tiles"][tile]])


def progress_kinds(s):
    return s["market"]["kinds"]


# specscore:implements feature/cities-and-knights#req:level-three
# Trade level three sells two equal commodities for any other card.
def pairs_trade(level):
    return level >= ABILITY_LEVEL


# Science level three makes up for a roll that brought the seat nothing.
def relief_due(alive, level, received):
    return alive and level >= ABILITY_LEVEL and received == 0


def progress_supply_left(s, kind):
    rows, slot, whole = (s["bank"], kind, PROGRESS_SUPPLY) if kind < 6 else (s["goods"], kind - 6, COMMODITY_SUPPLY)
    return max(0, whole - progress_total([row[slot] for row in rows[1:]]))


# Standard passes the cards each seat received, indexed by seat.
def progress_relief(s, received, runner):
    if not classic(s):
        return
    s["progress"]["queue"].extend([["relief", seat, None] for seat in progress_seats(s, s["p"])
                                   if relief_due(s["score"][seat] > 0, s["levels"][seat][0], received[seat])])
    if s["progress"]["queue"]:
        s["progressPlayed"] = ""
        progress_resume(s, runner)


def progress_rates(s, rates):
    kinds = s["progress"]["fleet"][:]
    if s["merchantSeat"] == s["p"]:
        kinds.append(s["terrain"][s["merchant"]][0])
    if classic(s) and pairs_trade(s["levels"][s["p"]][2]):
        kinds.extend([6, 7, 8])
    return [min(rate, 2) if i in kinds else rate for i, rate in enumerate(rates)]


def progress_price(s, m, base):
    if m[0] == "city" and s["progress"]["clinic"]:
        discounted = base[:]
        for kind, cap in s["progress"]["clinic"]:
            discounted[kind] = min(base[kind], cap)
        return discounted
    return base


def progress_units(s, p):
    # Check ownership before visiting the army. Keep site and unit order.
    sites = s["sites"]
    return [(v, unit[0], unit[1]) for v in range(len(sites)) if sites[v][0] == p for unit in sites[v][2]]


def progress_ready(s, kid):
    return s["progress"]["active"].get(str(kid), False)


# specscore:implements feature/cities-and-knights#req:knights-at-home
# A home keeps its knights ready. Grain readies only a knight outside, and
# that knight loses its readiness at the door. It leaves as inactive.
def ready_at(home, activated):
    return home > 0 or activated


def knight_ready(s, v, kid):
    return ready_at(s["sites"][v][1], progress_ready(s, kid))


def progress_promote(s, p, v, kid):
    units = progress_units(s, p)
    for site, i, rank in units:
        if site == v and i == kid:
            return (rank < 3 and kid not in s["progress"]["promoted"] and
                    (rank < 2 or s["levels"][p][1] >= 3) and
                    len([one for one in units if one[2] == rank + 1]) < 2)
    return False


def progress_applied(s, move):
    if move[0] == "city":
        # Each copy brought two price limits.
        s["progress"]["clinic"] = s["progress"]["clinic"][2:]
    elif move[0] == "promote":
        s["progress"]["promoted"].append(move[2])
    state = s["progress"]
    outside = {str(kid): True for p in range(1, len(s["score"])) for v, kid, _ in progress_units(s, p) if not s["sites"][v][1]}
    state["active"] = {key: True for key in state["active"] if key in outside}


def progress_roads(s, p):
    if not s["stock"][p]:
        return []
    taken = {(a, b): True for a, b, _ in s["roads"]}
    ends = {v: True for a, b, owner in s["roads"] if owner == p for v in [a, b]}
    return [["progress-build", a, b] for a, b in s["edges"] if (a, b) not in taken and
            any([s["sites"][v][0] == p or (s["sites"][v][0] == 0 and v in ends) for v in [a, b]])]


def progress_open_roads(s):
    degrees = {}
    for a, b, owner in s["roads"]:
        for v in (a, b):
            key = (owner, v)
            degrees[key] = degrees.get(key, 0) + 1
    return [["progress-remove", a, b] for a, b, owner in s["roads"] if
            any([progress_open_end(degrees[(owner, v)], s["sites"][v][0] == owner and
                                   (s["sites"][v][1] > 0 or bool(s["sites"][v][2]))) for v in (a, b)])]


def progress_open_end(degree, occupied):
    return degree == 1 and not occupied


def progress_withdraw(s, p, v, kid):
    site = s["sites"][v]
    if p != site[0]:
        fail("invalid knight custody")
    for j, unit in enumerate(site[2]):
        if unit[0] == kid:
            removed = site[2].pop(j)
            if not site[1] and not site[2]:
                site[0] = 0
            return removed
    fail("knight no longer present")


def progress_retreat(s, p, v):
    links = [[] for _ in s["sites"]]
    for a, b, owner in s["roads"]:
        if owner == p:
            links[a].append(b)
            links[b].append(a)
    visited, queue = {v: True}, [v]
    for _ in s["sites"]:
        if not queue:
            break
        u = queue.pop(0)
        for w in links[u]:
            if w not in visited and s["sites"][w][0] in (0, p):
                visited[w] = True
                queue.append(w)
    return [w for w in sorted(visited) if w != v and not s["sites"][w][0]]


# specscore:implements feature/cities-and-knights#req:displaced-knights
# The owner moves a displaced knight. Without a free corner it leaves the board.
def progress_retreats(s, p, v):
    return [["progress-retreat", w] for w in progress_retreat(s, p, v)] or [["progress-retreat", -1]]


# Standard has already moved the attacker onto the corner.
def progress_displaced(s, owner, v, unit):
    s["progressPlayed"] = ""
    progress_pending(s, "retreat", owner, [v, unit])


def progress_replacements(s, p, rank):
    units = progress_units(s, p)
    ends = {v: True for a, b, owner in s["roads"] if owner == p for v in [a, b] if not s["sites"][v][0]}
    ranks = [r for r in range(1, rank + 1) if len([unit for unit in units if unit[2] == r]) < 2]
    return [["progress-replace", v, r] for v in sorted(ends) for r in ranks]


def progress_total(values):
    total = 0
    for n in values:
        total += n
    return total


# specscore:implements feature/cities-and-knights#req:defence-progress
def progress_attack(s):
    s["barbarians"] += 1
    if s["barbarians"] < 7:
        return
    s["barbarians"] = 0
    if not s["robberOnline"]:
        s["robberOnline"] = True
        desert = [i for i, tile in enumerate(s["terrain"]) if tile[0] == -1]
        if desert:
            s["robber"] = desert[0]
    threat = len([base for _, base, _ in s["sites"] if base in (2, 3)])
    state, p = s["progress"], s["p"]
    strengths = {seat: progress_total([rank for v, kid, rank in progress_units(s, seat) if knight_ready(s, v, kid)])
                 for seat in progress_seats(s, p) if s["score"][seat] > 0}
    state["active"] = {}
    if progress_total(strengths.values()) >= threat:
        highest = max(strengths.values()) if strengths else 0
        classic = s.get("classic", False)
        leaders = [seat for seat in strengths if (highest > 0 or classic) and strengths[seat] == highest]
        if len(leaders) == 1:
            if not classic or progress_total(state["defence"]) < DEFENCE_TOKENS:
                state["defence"][leaders[0]] += 1
        elif leaders and any(state["decks"]):
            state["queue"].extend([["reward", seat, None] for seat in leaders])
    else:
        eligible = {seat: power for seat, power in strengths.items() if
                    any([owner == seat and base == 2 for owner, base, _ in s["sites"]])}
        if eligible:
            lowest = min(eligible.values())
            state["queue"].extend([["pillage", seat, None] for seat in eligible if eligible[seat] == lowest])


# specscore:implements feature/cities-and-knights#req:lost-cities
# Without a settlement piece the city piece stays on its side. It counts as a
# settlement, and Standard lets its owner upgrade no other home before it.
def lose_city(s, v):
    owner = s["sites"][v][0]
    lost = s.get("lostCities", [])
    settlements = [i for i, (p, base, _) in enumerate(s["sites"]) if p == owner and base == 1 and i not in lost]
    s["sites"][v][1], s["walls"][v] = 1, 0
    if s.get("classic", False) and len(settlements) >= SETTLEMENT_PIECES:
        s["lostCities"] = sorted(lost + [v])


def progress_validate_dice(dice):
    if (type(dice) != "list" or len(dice) != 3 or
        any([type(face) != "int" or (face < 1 or face > 6) for face in dice])):
        fail("invalid progress dice")


def progress_roll(s, dice, runner=None):
    progress_validate_dice(dice)
    _, red, event = dice
    state = s["progress"]
    state["owner"], state["dice"] = s["p"], []
    s["awards"], s["progressPlayed"] = [], ""
    if event <= len(PROGRESS_DECKS):
        deck = event - 1
        state["queue"].extend([["draw", seat, deck] for seat in progress_seats(s, s["p"])
                               if progress_eligible(s["score"][seat], s["levels"][seat][deck], red)])
    else:
        progress_attack(s)
    progress_resume(s, runner)


def progress_robber_targets(s, tile, p):
    return [seat for seat in progress_opponents(s, p) if progress_touches(s, tile, seat)]


def progress_robbery(s, victims):
    eligible = [seat for seat in victims if progress_total(progress_wallet(s, seat)) > 0]
    if eligible:
        s["progressRandom"] = [progress_total(progress_wallet(s, seat)) for seat in eligible]
    progress_pending(s, "robber-draw", s["p"], eligible)


def progress_pick(counts, sample):
    for kind, count in enumerate(counts):
        if sample < count:
            return kind
        sample -= count
    return -1


def progress_steal(s, seat, sample):
    kind = progress_pick(progress_wallet(s, seat), sample)
    if kind < 0:
        fail("invalid theft sample")
    progress_transfer(s, seat, s["p"], kind, 1)


def progress_eligible_number(kind, pip):
    return kind >= 0 and pip in (3, 4, 5, 9, 10, 11)


def progress_pips(s, other=-1):
    return [i for i, (kind, pip) in enumerate(s["terrain"]) if progress_eligible_number(kind, pip) and
            (other < 0 or pip != s["terrain"][other][1])]


def progress_intrigue(s, p):
    ends = {v: True for a, b, owner in s["roads"] if owner == p for v in [a, b]}
    return [["progress-displace", v, kid] for other in progress_opponents(s, p)
            for v, kid, _ in progress_units(s, other) if v in ends]


def progress_quantities(hand):
    counts = {}
    for card in hand:
        counts[card] = counts.get(card, 0) + 1
    return counts.items()


def merchant_tile(classic_game, kind, beside):
    return beside and (classic_game or kind >= 0)


def progress_menu(s, runner):
    phase, p, state = s["progressPhase"], s["p"], s["progress"]
    data = state["pending"]
    card = s["progressPlayed"]
    extra = []
    if classic(s):
        if phase == "harbor":
            extra = [["progress-later"]]
        elif phase == "merchant":
            # Classic games also let the merchant stand on the desert.
            extra = [["progress-merchant", i] for i, tile in enumerate(s["terrain"])
                     if tile[0] < 0 and merchant_tile(True, tile[0], progress_touches(s, i, p))]
    if phase + "-menu" in CARD_REQUIREMENTS.get(card, {}):
        result = progress_run_card(s, card, phase + "-menu", None, [], runner)
        return result["menu"] + extra
    if phase == "relief":
        return [["progress-kind", k] for k in progress_kinds(s) if k < 6 and progress_supply_left(s, k)] + [["progress-pass"]]
    if phase == "discard":
        return [["progress-discard", card] for card in {card: True for card in state["hands"][p]}]
    if phase == "reward":
        return [["progress-reward", i] for i, deck in enumerate(state["decks"]) if deck] or [["progress-pass"]]
    if phase == "pillage":
        return [["progress-pillage", v] for v, (owner, base, _) in enumerate(s["sites"]) if owner == p and base == 2]
    if phase == "retreat":
        return progress_retreats(s, p, data[0])
    if phase == "robber-seven":
        return [["progress-robber", i] for i in range(len(s["tiles"])) if i != s["robber"]]
    if phase == "robber-victim":
        return [["progress-steal", seat] for seat in data] or [["progress-steal", 0]]
    if phase == "robber-draw":
        return [["progress-draw"]]
    fail("unknown progress phase")


# Standard asks for this on a seven and when a knight chases the robber.
def progress_seven(s):
    if s["robberOnline"]:
        s["progressPlayed"] = ""
        progress_pending(s, "robber-seven", s["p"], None)


# specscore:implements feature/cities-and-knights#req:science-cards
# specscore:implements feature/cities-and-knights#req:commerce-cards
# specscore:implements feature/cities-and-knights#req:politics-cards
PROGRESS_PHASES = {
    "dialwright": "white",
    "bastion-works": "wall",
    "contour-survey": "number-first",
    "paver-crews": "road",
    "forge-tutors": "promote",
    "quayside-barter": "harbor",
    "tithe-audit": "audit-seat",
    "market-steward": "merchant",
    "convoy-license": "fleet",
    "bulk-requisition": "resource",
    "guild-requisition": "commodity",
    "right-of-way": "remove-road",
    "quiet-inquiry": "inquiry-seat",
    "border-writ": "intrigue",
    "roving-levy": "robber-levy",
    "pledge-levy": "pledge-seat",
}


def progress_debt(phase, score, target, total):
    if phase == "seizure":
        return total // 2 if target >= score else 0
    return min(2, total) if target > score else 0


# specscore:implements feature/cities-and-knights#req:scoped-card-effects
CARD_REQUIREMENTS = {
    "dialwright": {"play": [], "white-menu": [], "white": [], "red-menu": [], "red": ["server:progress-choice"]},
    "hoistwright": {"play": []},
    "bastion-works": {"play": [], "wall-menu": ["public:sites", "public:cities-and-knights.walls"], "wall": []},
    "contour-survey": {"play": [], "number-first-menu": ["public:terrain"], "number-first": [],
                       "number-second-menu": ["public:terrain", "server:progress-choice"], "number-second": ["server:progress-choice"]},
    "catchment": {"play": ["public:terrain", "public:sites", "public:cities-and-knights.corners", "server:resource-supply"]},
    "ward-clinic": {"play": []},
    "quarry-charter": {"play": ["public:terrain", "public:sites", "public:cities-and-knights.corners", "server:resource-supply"]},
    "paver-crews": {"play": [], "road-menu": ["public:roads", "public:sites", "public:cities-and-knights.edges", "public:piece-stock"],
                    "road": ["server:progress-choice"]},
    "forge-tutors": {"play": [], "promote-menu": ["public:sites", "public:cities-and-knights.levels", "server:progress-turn"],
                     "promote": ["server:progress-choice"]},
    "public-archive": {"draw": []},
    "right-of-way": {"play": [], "remove-road-menu": ["public:roads", "public:sites"], "remove-road": ["public:roads"],
                    "road-menu": ["public:roads", "public:sites", "public:cities-and-knights.edges", "public:piece-stock"],
                    "road": ["server:progress-choice"]},
    "mustering-call": {"play": ["public:sites"]},
    "quiet-inquiry": {"play": [], "inquiry-seat-menu": ["public:scores"], "inquiry-seat": [],
                      "inquiry-menu": ["target:progress-hand"], "inquiry": ["server:progress-choice"]},
    "border-writ": {"play": [], "intrigue-menu": ["public:roads", "public:sites", "public:scores"], "intrigue": ["public:sites"],
                    "retreat-menu": ["public:roads", "public:sites", "server:progress-choice"], "retreat": ["server:progress-choice"]},
    "seizure-order": {"play": ["public:scores", "public:cities-and-knights.hand-totals"],
                      "seizure-menu": ["responder:resources", "responder:commodities"], "seizure": ["server:progress-choice"]},
    "roving-levy": {"play": [], "robber-levy-menu": ["public:cities-and-knights.robber", "public:cities-and-knights.corners"],
                    "robber-levy": ["public:cities-and-knights.corners", "public:sites", "public:scores", "public:cities-and-knights.hand-totals"],
                    "robber-draw-menu": [], "robber-draw": ["target:blind-card"]},
    "pledge-levy": {"play": [], "pledge-seat-menu": ["public:scores", "public:sites"], "pledge-seat": [],
                    "pledge-take-menu": ["public:sites"],
                    "pledge-take": ["public:sites", "public:knight-readiness"],
                    "pledge-replace-menu": ["public:sites", "public:roads", "server:progress-choice"],
                    "pledge-replace": ["server:progress-choice"]},
    "civic-charter": {"draw": []},
    "tribute-feast": {"play": ["public:scores", "public:cities-and-knights.hand-totals"],
                      "tribute-menu": ["responder:resources", "responder:commodities"], "tribute": ["server:progress-choice"]},
    "quayside-barter": {"play": [], "harbor-menu": ["actor:resources", "public:scores", "server:progress-turn", "public:cities-and-knights.kinds"],
                        "harbor": [], "harbor-reply-menu": ["responder:commodities", "server:progress-choice"],
                        "harbor-reply": ["server:progress-choice", "actor:resources", "server:progress-turn", "public:scores", "public:cities-and-knights.kinds"]},
    "tithe-audit": {"play": [], "audit-seat-menu": ["public:scores"], "audit-seat": [],
                    "audit-take-menu": ["target:resources", "target:commodities"],
                    "audit-take": ["server:progress-choice", "public:cities-and-knights.hand-totals"]},
    "market-steward": {"play": [], "merchant-menu": ["public:terrain", "public:sites", "public:cities-and-knights.corners"], "merchant": []},
    "convoy-license": {"play": [], "fleet-menu": ["public:cities-and-knights.kinds"], "fleet": []},
    "bulk-requisition": {"play": [], "resource-menu": ["public:cities-and-knights.kinds"], "resource": ["target:resource-count"]},
    "guild-requisition": {"play": [], "commodity-menu": ["public:cities-and-knights.kinds"], "commodity": ["target:commodity-count"]},
}


def progress_local_read(source, allowed, actor, responder, targets, need, subject):
    if need not in allowed:
        fail("undeclared card read " + need)
    scope = need.split(":")[0]
    if scope == "target":
        if len(subject) != 1 or subject[0] not in targets:
            fail("unauthorized target card read")
        return source(need, subject[0])
    if subject:
        fail("seat argument requires a target read")
    if scope == "responder" and not responder:
        fail("no authorized responder")
    return source(need, actor if scope == "actor" else responder if scope == "responder" else 0)


def progress_card_targets(s, phase, actor):
    data = s["progress"]["pending"]
    if phase == "inquiry-menu":
        return [data]
    if phase == "audit-take-menu":
        return [data[0]]
    if phase == "robber-draw":
        return data[:]
    if phase in ("resource", "commodity"):
        return progress_opponents(s, actor)
    return []


def progress_card_fact(s, card, move, samples, need, seat):
    domain = need.split(":")[1]
    state = s["progress"]
    if domain == "resources":
        return s["bank"][seat][:]
    if domain == "commodities":
        return s["goods"][seat][:]
    if domain == "progress-hand":
        return state["hands"][seat][:]
    if domain == "resource-count":
        return s["bank"][seat][move[1]]
    if domain == "commodity-count":
        return s["goods"][seat][move[1] - 6]
    if domain == "blind-card":
        index = state["pending"].index(seat)
        return progress_pick(progress_wallet(s, seat), samples[index])
    if domain == "resource-supply":
        kind = 4 if card == "catchment" else 1
        return max(0, PROGRESS_SUPPLY - progress_total([row[kind] for row in s["bank"][1:]]))
    if domain == "progress-choice":
        data = state["pending"]
        return [v[:] if type(v) == "list" else v for v in data] if type(data) == "list" else data
    if domain == "progress-turn":
        return state["harborUsed"][:] if card == "quayside-barter" else state["promoted"][:]
    if domain == "knight-readiness":
        return dict(state["active"])
    if domain == "piece-stock":
        return s["stock"][:]
    if domain == "cities-and-knights.hand-totals":
        return [0] + [progress_total(progress_wallet(s, p)) for p in range(1, len(s["score"]))]
    if domain == "cities-and-knights.kinds":
        return progress_kinds(s)[:]
    if domain == "cities-and-knights.robber":
        return s["robber"]
    if domain == "sites":
        return [[owner, base, [unit[:] for unit in army]] for owner, base, army in s["sites"]]
    fields = {"scores":"score", "terrain":"terrain", "roads":"roads",
              "cities-and-knights.corners":"tiles", "cities-and-knights.edges":"edges",
              "cities-and-knights.levels":"levels", "cities-and-knights.walls":"walls"}
    if domain not in fields:
        fail("unknown Cities card fact " + need)
    return [row[:] if type(row) == "list" else row for row in s[fields[domain]]]


def progress_run_card(s, card, phase, move, samples, runner, actor=0):
    needs = CARD_REQUIREMENTS.get(card, {}).get(phase)
    if needs == None:
        fail("unavailable card phase")
    owner = actor or s["progress"]["owner"]
    current = actor or s["p"]
    # The roller may itself owe surrender after an interactive effect only
    # if explicitly addressed by a future rule. Current public profiles do not.
    responder = current if current != owner else 0
    targets = progress_card_targets(s, phase, owner)
    command = {"actor":owner, "seat":current, "move":move, "targets":targets}
    source = lambda need, seat: progress_card_fact(s, card, move, samples, need, seat)
    if runner != None:
        return runner(card, phase, command, owner, responder, targets, source)
    read = lambda need, *subject: progress_local_read(source, needs, owner, responder, targets, need, subject)
    return card_effect(card, phase, command, read)


def progress_card_sides(scores, p):
    n = len(scores) - 1
    return [seat for seat in [(p - 1 + offset) % n + 1 for offset in range(1, n)] if scores[seat] > 0]


def progress_card_offers(read, p, outgoing=-1):
    hand = read("actor:resources")
    scores = read("public:scores")
    used = read("server:progress-turn")
    resources = [k for k in read("public:cities-and-knights.kinds") if k < 6 and hand[k] > int(k == outgoing)]
    return [["progress-offer", other, k] for other in progress_card_sides(scores, p) if other not in used for k in resources]


def progress_card_options(phase, p, target, read):
    passed = [["progress-pass"]]
    if phase in ("white", "red"):
        return [["progress-die", face] for face in range(1, 7)]
    if phase == "wall":
        sites, walls = read("public:sites"), read("public:cities-and-knights.walls")
        s = {"p":p, "sites":sites, "walls":walls}
        return passed + [["progress-wall", v] for v in range(len(sites)) if wall_site(s, v)]
    if phase in ("number-first", "number-second"):
        terrain = read("public:terrain")
        first = read("server:progress-choice") if phase == "number-second" else -1
        return passed + [["progress-number", i] for i in progress_pips({"terrain":terrain}, first)]
    if phase == "road":
        s = {"roads":read("public:roads"), "sites":read("public:sites"),
             "edges":read("public:cities-and-knights.edges"), "stock":read("public:piece-stock")}
        return passed + progress_roads(s, p)
    if phase == "promote":
        s = {"sites":read("public:sites"), "levels":read("public:cities-and-knights.levels"),
             "progress":{"promoted":read("server:progress-turn")}}
        return passed + [["progress-promote", v, kid] for v, kid, _ in progress_units(s, p) if progress_promote(s, p, v, kid)]
    if phase == "harbor":
        return passed + progress_card_offers(read, p)
    if phase == "harbor-reply":
        goods, offer = read("responder:commodities"), read("server:progress-choice")
        return [["progress-reply", k + 6, offer] for k, n in enumerate(goods) if n] or passed
    if phase in ("audit-seat", "inquiry-seat", "pledge-seat"):
        scores = read("public:scores")
        rivals = progress_card_sides(scores, p)
        if phase == "audit-seat":
            rivals = [other for other in rivals if scores[other] > scores[p]]
        if phase == "pledge-seat":
            s = {"sites":read("public:sites")}
            rivals = [other for other in rivals if progress_units(s, other)]
        return passed + [["progress-seat", other] for other in rivals]
    if phase == "audit-take":
        hand = read("target:resources", target[0]) + read("target:commodities", target[0])
        return [["progress-take", k, n] for k, n in enumerate(hand) if n] or passed
    if phase == "merchant":
        terrain = read("public:terrain")
        s = {"sites":read("public:sites"), "tiles":read("public:cities-and-knights.corners")}
        return passed + [["progress-merchant", i] for i, (kind, _) in enumerate(terrain) if kind >= 0 and progress_touches(s, i, p)]
    if phase in ("fleet", "resource", "commodity"):
        kinds = [k for k in read("public:cities-and-knights.kinds") if phase == "fleet" or (phase == "resource") == (k < 6)]
        return passed + [["progress-kind", k] for k in kinds]
    if phase == "remove-road":
        return passed + progress_open_roads({"roads":read("public:roads"), "sites":read("public:sites")})
    if phase == "inquiry":
        hand = read("target:progress-hand", target[0])
        return passed + [["progress-take-card", card, count] for card, count in progress_quantities(hand)]
    if phase == "intrigue":
        s = {"roads":read("public:roads"), "sites":read("public:sites"), "score":read("public:scores")}
        return passed + progress_intrigue(s, p)
    if phase == "retreat":
        s = {"roads":read("public:roads"), "sites":read("public:sites")}
        return progress_retreats(s, p, read("server:progress-choice")[0])
    if phase in ("seizure", "tribute"):
        hand = read("responder:resources") + read("responder:commodities")
        return [["progress-give", k] for k, n in enumerate(hand) if n]
    if phase == "robber-levy":
        robber = read("public:cities-and-knights.robber")
        return [["progress-robber", i] for i in range(len(read("public:cities-and-knights.corners"))) if i != robber]
    if phase == "robber-draw":
        return [["progress-draw"]]
    if phase == "pledge-take":
        s = {"sites":read("public:sites")}
        return [["progress-knight", v, kid] for v, kid, _ in progress_units(s, p)]
    if phase == "pledge-replace":
        board = {"roads":read("public:roads"), "sites":read("public:sites")}
        return passed + progress_replacements(board, p, read("server:progress-choice")[0])
    fail("unknown scoped card menu")


def progress_card_start(card, actor, read):
    phase = PROGRESS_PHASES.get(card)
    if phase:
        return {"next":[phase, actor, 2 if phase in ("road", "promote") else None]}
    if card == "hoistwright":
        return {"effects":[["modifier", "crane", 1]]}
    if card == "ward-clinic":
        return {"effects":[["modifier", "clinic", [[1,2],[4,1]]]]}
    if card in ("catchment", "quarry-charter"):
        terrain = read("public:terrain")
        s = {"sites":read("public:sites"), "tiles":read("public:cities-and-knights.corners")}
        kind = 4 if card == "catchment" else 1
        tiles = [i for i, tile in enumerate(terrain) if tile[0] == kind and progress_touches(s, i, actor)]
        return {"effects":[["gain", actor, kind, min(2 * len(tiles), read("server:resource-supply"))]]}
    if card == "mustering-call":
        s = {"sites":read("public:sites")}
        return {"effects":[["ready", kid] for v, kid, _ in progress_units(s, actor) if not s["sites"][v][1]]}
    if card in ("seizure-order", "tribute-feast"):
        phase = "seizure" if card == "seizure-order" else "tribute"
        scores, totals = read("public:scores"), read("public:cities-and-knights.hand-totals")
        debts = [[p, progress_debt(phase, scores[actor], scores[p], totals[p])] for p in progress_card_sides(scores, actor)]
        return {"queue":[[phase, p, debt] for p, debt in debts if debt]}
    fail("unbound progress effect")


def progress_event(card, kind):
    return ["progress." + kind, card, "progress.cards." + kind, 1]


def card_effect(card, phase, command, read):
    if phase not in CARD_REQUIREMENTS.get(card, {}):
        fail("unavailable card phase")
    if phase == "draw":
        return {"point":1, "event":progress_event(card, "revealed")}
    actor, p, move, targets = command["actor"], command["seat"], command["move"], command["targets"]
    if phase == "play":
        plan = progress_card_start(card, actor, read)
        plan["event"] = progress_event(card, "played")
        return plan
    if phase.endswith("-menu"):
        return {"menu":progress_card_options(phase[:-5], p, targets, read)}
    if (move == ["progress-pass"] and phase != "harbor-reply") or (move == ["progress-later"] and phase == "harbor"):
        return {}
    if phase == "white":
        return {"next":["red", p, move[1]]}
    if phase == "red":
        return {"effects":[["dice", read("server:progress-choice"), move[1]]]}
    if phase == "wall":
        return {"effects":[["wall", move[1], p]]}
    if phase == "number-first":
        return {"next":["number-second", p, move[1]]}
    if phase == "number-second":
        return {"effects":[["number", read("server:progress-choice"), move[1]]]}
    if phase in ("road", "promote"):
        remaining = read("server:progress-choice")
        return {"effects":[[phase, p] + move[1:]], "next":[phase, p, remaining - 1] if remaining > 1 else None}
    if phase == "harbor":
        other, resource = move[1:]
        return {"effects":[["harbor-used", other]], "next":["harbor-reply", other, resource]}
    if phase == "harbor-reply":
        resource = read("server:progress-choice")
        sent = move != ["progress-pass"]
        effects = [["transfer", actor, p, resource, 1], ["transfer", p, actor, move[1], 1]] if sent else []
        next_offer = progress_card_offers(read, actor, resource if sent else -1)
        return {"effects":effects, "next":["harbor", actor, None] if next_offer else None}
    if phase == "audit-seat":
        return {"next":["audit-take", p, [move[1], 2]]}
    if phase == "audit-take":
        other, remaining = read("server:progress-choice")
        total = read("public:cities-and-knights.hand-totals")[other]
        return {"effects":[["transfer", other, p, move[1], 1]],
                "next":[phase, p, [other, remaining - 1]] if remaining > 1 and total > 1 else None}
    if phase == "merchant":
        return {"effects":[["merchant", move[1], p]]}
    if phase == "fleet":
        return {"effects":[["fleet", move[1]]]}
    if phase in ("resource", "commodity"):
        need = "target:resource-count" if phase == "resource" else "target:commodity-count"
        limit = 2 if phase == "resource" else 1
        return {"effects":[["transfer", other, p, move[1], min(limit, read(need, other))] for other in targets]}
    if phase == "remove-road":
        a, b = move[1:]
        owner = [owner for src, dst, owner in read("public:roads") if src == a and dst == b][0]
        return {"effects":[["remove-road", a, b, owner]], "next":["road", p, 1] if p == owner else None}
    if phase == "inquiry-seat":
        return {"next":["inquiry", p, move[1]]}
    if phase == "inquiry":
        return {"effects":[["take-progress", read("server:progress-choice"), p, move[1]]]}
    if phase == "intrigue":
        sites = read("public:sites")
        v, kid = move[1:]
        other = sites[v][0]
        unit = [unit for unit in sites[v][2] if unit[0] == kid][0]
        return {"effects":[["withdraw", other, v, kid]], "next":["retreat", other, [v, unit]]}
    if phase == "retreat":
        unit = read("server:progress-choice")[1]
        return {"effects":[["retreat", p, move[1], unit]]}
    if phase in ("seizure", "tribute"):
        remaining = read("server:progress-choice")
        return {"effects":[["transfer", p, actor if phase == "tribute" else 0, move[1], 1]],
                "next":[phase, p, remaining - 1] if remaining > 1 else None}
    if phase == "robber-levy":
        tile = move[1]
        s = {"sites":read("public:sites"), "tiles":read("public:cities-and-knights.corners"), "score":read("public:scores")}
        totals = read("public:cities-and-knights.hand-totals")
        victims = [seat for seat in progress_robber_targets(s, tile, p) if totals[seat] > 0]
        return {"effects":[["robber", tile, [totals[seat] for seat in victims]]], "next":["robber-draw", p, victims]}
    if phase == "robber-draw":
        return {"effects":[["transfer", seat, p, read("target:blind-card", seat), 1] for seat in targets]}
    if phase == "pledge-seat":
        return {"next":["pledge-take", move[1], None]}
    if phase == "pledge-take":
        v, kid = move[1:]
        rank = [rank for _, candidate, rank in progress_units({"sites":read("public:sites")}, p) if candidate == kid][0]
        active = read("public:knight-readiness").get(str(kid), False)
        return {"effects":[["withdraw", p, v, kid], ["disband", kid]], "next":["pledge-replace", actor, [rank, active]]}
    if phase == "pledge-replace":
        return {"effects":[["replace", p, move[1], move[2], read("server:progress-choice")[1]]]}
    fail("invalid scoped progress decision")


def progress_apply_effect(s, effect):
    op = effect[0]
    state = s["progress"]
    if op == "modifier":
        kind, value = effect[1:]
        if kind not in ("crane", "clinic"):
            fail("unknown card modifier")
        # In a classic game each copy counts for a purchase of its own.
        state[kind] = state[kind] + value if classic(s) else value
    elif op == "gain":
        progress_adjust(s, effect[1], effect[2], effect[3])
    elif op == "transfer":
        progress_transfer(s, effect[1], effect[2], effect[3], effect[4])
    elif op == "ready":
        state["active"][str(effect[1])] = True
    elif op == "dice":
        state["dice"], s["before"] = effect[1:], False
    elif op == "wall":
        s["walls"][effect[1]] = effect[2]
    elif op == "number":
        a, b = effect[1:]
        terrain = s["terrain"]
        terrain[a][1], terrain[b][1] = terrain[b][1], terrain[a][1]
        if "odds" in s:
            odds = s["odds"]
            odds[a], odds[b] = odds[b], odds[a]
    elif op == "road":
        p, a, b = effect[1:]
        s["roads"].append([a, b, p])
        s["stock"][p] -= 1
    elif op == "promote":
        _, v, kid = effect[1:]
        for unit in s["sites"][v][2]:
            if unit[0] == kid:
                unit[1] += 1
        state["promoted"].append(kid)
    elif op == "harbor-used":
        state["harborUsed"].append(effect[1])
    elif op == "merchant":
        s["merchant"], s["merchantSeat"] = effect[1:]
    elif op == "fleet":
        if effect[1] not in state["fleet"]:
            state["fleet"].append(effect[1])
    elif op == "remove-road":
        s["roads"].remove(effect[1:])
        s["stock"][effect[3]] += 1
    elif op == "take-progress":
        other, p, card = effect[1:]
        state["hands"][other].remove(card)
        state["hands"][p].append(card)
        s["cards"][other] -= 1
        s["cards"][p] += 1
    elif op == "withdraw":
        progress_withdraw(s, effect[1], effect[2], effect[3])
    elif op == "disband":
        state["active"].pop(str(effect[1]), None)
    elif op == "retreat":
        p, v, unit = effect[1:]
        if v >= 0:
            s["sites"][v] = [p, 0, [unit]]
        else:
            state["active"].pop(str(unit[0]), None)
    elif op == "robber":
        s["robber"] = effect[1]
        if effect[2]:
            s["progressRandom"] = effect[2]
    elif op == "replace":
        p, v, rank, active = effect[1:]
        s["serial"] += 1
        s["sites"][v] = [p, 0, [[s["serial"], rank]]]
        if active:
            state["active"][str(s["serial"])] = True
    else:
        fail("unbound card effect operation")


def progress_apply_plan(s, plan, runner):
    for effect in plan.get("effects", []):
        progress_apply_effect(s, effect)
    s["progress"]["queue"].extend(plan.get("queue", []))
    pending = plan.get("next")
    if pending:
        phase, p, data = pending
        progress_pending(s, phase, p, data)
    else:
        progress_resume(s, runner)


def progress_play_card(s, move, runner):
    p = s["p"]
    timing = "before-roll" if s["before"] else "action"
    if (timing == "action" and not s["die"]) or move not in progress_plays(s, timing):
        fail("progress card unavailable")
    card = move[1]
    plan = progress_run_card(s, card, "play", move, [], runner)
    if plan.get("event") != progress_event(card, "played"):
        fail("invalid played card effect")
    progress_recycle(s, p, card)
    if classic(s) and card == "quayside-barter":
        # Each copy allows one offer to every opponent.
        s["progress"]["harborUsed"] = []
    s["progressPlayed"] = plan["event"][1]
    progress_apply_plan(s, plan, runner)


def progress_result(s, move, samples, runner):
    state, phase, p = s["progress"], s["progressPhase"], s["p"]
    data, owner = state["pending"], state["owner"]
    card = s["progressPlayed"]
    if phase == "harbor" and classic(s):
        # A pass gives the other offers up.
        state.pop("barterOpen", None)
        if move == ["progress-later"]:
            state["barterOpen"] = True
    if phase in CARD_REQUIREMENTS.get(card, {}):
        plan = progress_run_card(s, card, phase, move, samples, runner)
        if phase == "harbor-reply" and classic(s) and not plan.get("next"):
            # The hand ran out first. Keep the offers that are left.
            if any([seat not in state["harborUsed"] for seat in progress_opponents(s, owner)]):
                state["barterOpen"] = True
        progress_apply_plan(s, plan, runner)
        return
    if phase == "relief":
        if move[0] == "progress-kind":
            progress_adjust(s, p, move[1], 1)
    elif phase == "discard":
        progress_recycle(s, p, move[1])
        if s["cards"][p] > PROGRESS_CAP:
            progress_pending(s, phase, p, None)
            return
    elif phase == "reward":
        if move[0] == "progress-reward":
            progress_draw(s, p, move[1], runner)
        if p != owner and s["cards"][p] > PROGRESS_CAP:
            progress_pending(s, "discard", p, None)
            return
    elif phase == "pillage":
        lose_city(s, move[1])
    elif phase == "retreat":
        progress_apply_effect(s, ["retreat", p, move[1], data[1]])
    elif phase == "robber-seven":
        s["robber"] = move[1]
        targets = progress_robber_targets(s, s["robber"], p)
        progress_pending(s, "robber-victim", p, targets)
        return
    elif phase == "robber-victim":
        progress_robbery(s, [move[1]] if move[1] else [])
        return
    elif phase == "robber-draw":
        for seat, index in zip(data, samples):
            progress_steal(s, seat, index)
    else:
        fail("invalid progress decision")
    progress_resume(s, runner)


def progress_step(s, arg, runner):
    if type(arg) != "list" or len(arg) != 2 or type(arg[0]) != "list" or type(arg[1]) != "list":
        fail("invalid progress command")
    move, samples = arg
    phase = s["progressPhase"]
    bounds = s.get("progressRandom", [])
    if len(samples) != len(bounds) or any([type(i) != "int" or (i < 0 or i >= b) for i, b in zip(samples, bounds)]):
        fail("invalid progress entropy")
    if phase:
        if move not in s["menu"]:
            fail("stale or invalid progress decision")
        progress_result(s, move, samples, runner)
    elif s["before"] and move == ["wait"]:
        s["before"], s["menu"] = False, []
    elif move == ["progress-barter"]:
        if s["before"] or not s["die"] or not barter_open(s):
            fail("progress card unavailable")
        s["progressPlayed"] = "quayside-barter"
        progress_pending(s, "harbor", s["p"], None)
    else:
        progress_play_card(s, move, runner)


def city_progress(s, op, arg, runner=None):
    if op == "catalog":
        return PROGRESS_CATALOG
    if op == "init":
        progress_init(s, arg)
    elif op == "begin":
        progress_begin(s)
    elif op == "dice":
        progress_validate_dice(arg)
        return (s["progress"]["dice"] or arg[:2]) + [arg[2]]
    elif op == "roll":
        progress_roll(s, arg, runner)
    elif op == "seven":
        progress_seven(s)
    elif op == "displaced":
        progress_displaced(s, arg[0], arg[1], arg[2])
    elif op == "relief":
        progress_relief(s, arg, runner)
    elif op == "choices":
        return progress_plays(s, "action") + ([["progress-barter"]] if barter_open(s) else [])
    elif op == "step":
        progress_step(s, arg, runner)
    elif op == "end":
        progress_end(s)
    elif op == "score":
        progress_score(s)
    elif op == "finish":
        progress_eliminate(s, arg)
    elif op == "rates":
        return progress_rates(s, arg)
    elif op == "price":
        return progress_price(s, arg[0], arg[1])
    elif op == "applied":
        progress_applied(s, arg)
    elif op == "block":
        return s["robber"] == arg
    else:
        fail("unknown progress operation")
    if op in ("roll", "step", "end", "seven", "displaced", "relief") and s["progressPhase"]:
        s["menu"] = progress_menu(s, runner)
        # Single public pass after the first free road or promotion has no
        # further decision. This never elides a private opponent response.
        if s["progressPhase"] in ("road", "promote") and s["menu"] == [["progress-pass"]]:
            progress_resume(s, runner)
        elif not s["menu"]:
            fail("missing progress choice")
    return s
