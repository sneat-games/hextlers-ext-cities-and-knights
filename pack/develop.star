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

# Standard's six resource slots are wood, stone, brick, iron, grain, wool.
# Guild -1 means no commodity. Only terrain -1 (desert) pays nothing.
TERRAIN_GUILDS = {-1: -1, 0: 0, 1: 1, 2: -1, 3: -1, 4: -1, 5: 2}

def city_setup(s):
    s["walls"] = [0]*len(s["sites"])
    if "cost" in s:
        s["cost"]["wall"] = WALL_PRICE[:]
    s["cityRules"] = CITY_RULES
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

def can_wall(s, i):
    p = s["p"]
    if type(i) != "int" or i < 0 or i >= len(s["sites"]):
        return False
    owner, base, _ = s["sites"][i]
    return (owner == p and base in (2,3) and not s["walls"][i] and
            wall_count(s,p) < 3 and s["bank"][p][2] >= WALL_PRICE[2])

# specscore:implements feature/cities-and-knights#req:improvements
def city_offers(s):
    levels = s["levels"][s["p"]]
    moves = [["improve", j, level + 1] for j, level in enumerate(levels)
             if level < len(s["cityRules"]["price"])]
    return moves + [["wall", i] for i in range(len(s["sites"])) if can_wall(s,i)]

def city_permit(s, m):
    if not m:
        return False
    if m[0] == "wall":
        return len(m) == 2 and can_wall(s,m[1])
    if m[0] == "metropolis":
        return max(s["levels"][s["p"]]) >= s["cityRules"]["unlock"]
    if m[0] != "improve":
        return True
    if len(m) != 3 or type(m[1]) != "int" or type(m[2]) != "int":
        return False
    p, j, target = s["p"], m[1], m[2]
    prices = s["cityRules"]["price"]
    if j < 0 or j >= 3 or target < 1 or target > len(prices):
        return False
    if target != s["levels"][p][j] + 1 or s["goods"][p][j] < prices[target - 1]:
        return False
    for owner, base, _ in s["sites"]:
        if p == owner and base in (2, 3):
            return True
    return False

def city_apply(s, m):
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
    s["goods"][p][j] -= rules["price"][target - 1]
    s["levels"][p][j] = target
    for i, amount in enumerate(rules["reward"][j]):
        s["bank"][p][i] += amount
