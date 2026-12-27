"""Check actual authority state against the independent Lean transition results."""
from copy import deepcopy
from itertools import groupby

from check import require

def change_wallet(state, seat, kind, delta):
    if seat:
        row = state["bank"][seat] if kind < 6 else state["goods"][seat]
        row[kind % 6] += delta


def apply_modeled_effect(state, effect):
    progress = state["progress"]
    kind, *args = effect
    if kind == "transfer":
        payer, recipient, card, amount = args
        change_wallet(state, payer, card, -amount)
        change_wallet(state, recipient, card, amount)
    elif kind == "gain":
        change_wallet(state, *args)
    elif kind == "modifier":
        name, value = args
        progress[name] = value
    elif kind == "ready":
        progress["active"][str(args[0])] = True
    elif kind == "disband":
        progress["active"].pop(str(args[0]), None)
    elif kind == "dice":
        progress["dice"], state["before"] = args, False
    elif kind == "wall":
        site, owner = args
        state["walls"][site] = owner
    elif kind == "number":
        first, second = args
        left, right = state["terrain"][first], state["terrain"][second]
        left[1], right[1] = right[1], left[1]
        odds = state["odds"]
        odds[first], odds[second] = odds[second], odds[first]
    elif kind == "road":
        owner, a, b = args
        state["roads"].append([a, b, owner])
        state["stock"][owner] -= 1
    elif kind == "remove-road":
        state["roads"].remove(args)
        state["stock"][args[-1]] += 1
    elif kind == "promote":
        _, site, knight = args
        unit = next(unit for unit in state["sites"][site][2] if unit[0] == knight)
        unit[1] += 1
        progress["promoted"].append(knight)
    elif kind == "harbor-used":
        progress["harborUsed"].append(args[0])
    elif kind == "merchant":
        state["merchant"], state["merchantSeat"] = args
    elif kind == "fleet":
        if args[0] not in progress["fleet"]:
            progress["fleet"].append(args[0])
    elif kind == "take-progress":
        owner, recipient, card = args
        progress["hands"][owner].remove(card)
        progress["hands"][recipient].append(card)
        state["cards"][owner] -= 1
        state["cards"][recipient] += 1
    elif kind == "withdraw":
        owner, site, knight = args
        piece = state["sites"][site]
        require(piece[0] == owner, "Wrong modeled knight custodian")
        piece[2] = [unit for unit in piece[2] if unit[0] != knight]
        if not (piece[1] or piece[2]):
            piece[0] = 0
    elif kind == "retreat":
        owner, site, unit = args
        if site >= 0:
            state["sites"][site] = [owner, 0, [unit]]
        else:
            progress["active"].pop(str(unit[0]), None)
    elif kind == "robber":
        state["robber"], bounds = args
        if bounds:
            state["progressRandom"] = bounds
    elif kind == "replace":
        owner, site, rank, active = args
        state["serial"] += 1
        state["sites"][site] = [owner, 0, [[state["serial"], rank]]]
        if active:
            progress["active"][str(state["serial"])] = True
    else:
        raise RuntimeError(f"Unknown modeled effect {kind}")


def check_group(cases, results, compact_ids):
    first = cases[0]
    before, after = first["before"], first["after"]
    expected = deepcopy(before)
    plans = [(case, results[case["name"]]) for case in cases]
    named = first["name"]

    for case, plan in plans:
        if case["phase"] == "draw":
            seat, card = case["actor"], case["card"]
            deck, code = compact_ids[card]
            previous = before["progress"]["decks"][deck]
            require(previous[0] == code and after["progress"]["decks"][deck] == previous[1:],
                    f"{named}: point card is the next physical copy")
            require(after["revealed"][seat] == before["revealed"][seat] + [card],
                    f"{named}: reveal state differs")
            require(after["cards"][seat] == before["cards"][seat], f"{named}: point enters private hand")
    decisions = [(case, plan) for case, plan in plans if not case["phase"].endswith("-menu") and case["phase"] != "draw"]
    if not decisions:
        return
    require(len(decisions) == 1, f"{named}: expected a single card decision")
    case, plan = decisions[0]

    pending = plan.get("next")
    queue = expected["progress"]["queue"] + plan.get("queue", [])
    if pending is None and queue:
        pending, queue = queue[0], queue[1:]
    if case["phase"] == "play":
        seat, card = case["actor"], plan["event"][1]
        deck, code = compact_ids[card]
        expected["progress"]["hands"][seat].remove(card)
        expected["progress"]["decks"][deck].append(code)
        expected["cards"][seat] -= 1
        expected["progressPlayed"] = card
    for effect in plan.get("effects", []):
        apply_modeled_effect(expected, effect)

    menus = [(request, model["menu"]) for request, model in plans if "menu" in model]
    if pending:
        phase, actor, data = pending
        require(len(menus) == 1 and menus[0][0]["phase"] == phase + "-menu", f"{named}: missing modeled ordered menu")
        request, choices = menus[0]
        require(request["command"]["seat"] == actor, f"{named}: menu assigned to the wrong seat")
        if phase in ("road", "promote") and choices == [["progress-pass"]]:
            pending, choices = None, []
    else:
        require(not menus, f"{named}: unexpected decision menu after completion")
        choices = []
    phase, actor, data = pending if pending else ["", before["progress"]["owner"], None]
    if not pending:
        expected.pop("progressRandom", None)
    expected.update(p=actor, progressPhase=phase, menu=choices)
    expected["progress"].update(pending=data, queue=queue)
    keys = expected.keys() | after.keys()
    changed = sorted(key for key in keys if key not in expected or key not in after or expected[key] != after[key])
    require(not changed, f"{named}: actual state differs at {', '.join(changed)}")


def verify_authority_states(traces, results, manifest):
    compact_ids = {}
    for deck, name in enumerate(("science", "politics", "commerce")):
        identifiers = [card["id"] for card in manifest["progressCards"] if card["deck"] == name]
        compact_ids.update({card: (deck, index) for index, card in enumerate(identifiers)})
    for _, cases in groupby(traces, key=lambda case: case["group"]):
        check_group(list(cases), results, compact_ids)
