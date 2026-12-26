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
