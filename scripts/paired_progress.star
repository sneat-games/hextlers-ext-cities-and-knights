# specscore:verifies feature/cities-and-knights#ac:card-effects
def progress(s, op, arg):
    if observe_progress != None:
        observe_progress("before",s,arg)
    result = city_progress(s, op, arg, scoped_runner)
    if observe_progress != None:
        observe_progress("after",s,arg)
    return result

CITY = {"setup":city_setup,"produce":city_produce,"offers":city_offers,"permit":city_permit,
        "apply":city_apply,"event":city_event,"limit":city_limit,"reconcile":city_reconcile,
        "progress":progress}
IRON = {"id":"iron-world","setup":iron_setup,"produce":iron_produce,
        "offers":iron_offers,"apply":iron_apply,"permit":iron_permit}


def same(got, want):
    if got != want:
        fail("got " + repr(got) + ", expected " + repr(want))


def ask(action, *args):
    return action == "develop" and develop(*args) == "developed"


def command(commands, s, op, arg, extras):
    updated = standard_play(s, op, arg, ask, None, None, extras, CITY)
    commands.append([op, arg, state_digest(updated)])
    return updated


def step(commands, s, index, extras):
    samples = [bound - 1 for bound in s.get("progressRandom", [])]
    command(commands, s, "step", [index, samples] if samples else index, extras)


def choose(commands, s, move, extras):
    step(commands, s, s["menu"].index(move), extras)


def unwind(commands, s, extras):
    picked = []
    for _ in range(128):
        phase = s["progressPhase"]
        if not (phase or s["discard"]):
            return picked
        moves = s["menu"]
        index = scout_choose(moves, 1, 1, 1, True)
        same(index, 0)
        if len(moves) > 1 and moves[0] == ["progress-pass"]:
            index = 1
        if phase in ("resource", "commodity", "fleet"):
            rival = 3 - s["p"]
            hand = s["bank"][rival] + s["goods"][rival]
            choices = [i for i, move in enumerate(moves) if move[0] == "progress-kind" and
                       (s["market"]["rates"][move[1]] > 2 if phase == "fleet" else hand[move[1]] > 0)]
            if not choices:
                fail("missing beneficial rate or requisition")
            index = choices[0]
        if phase == "road" and picked and picked[-1][0] == "remove-road":
            alternative = [i for i, move in enumerate(moves) if move[0] == "progress-build" and move[1:] != picked[-1][1][1:]]
            if alternative:
                index = alternative[0]
        if phase == "robber-levy":
            rival = 3 - s["p"]
            targets = [i for i, move in enumerate(moves) if any([s["sites"][v][0] == rival and s["sites"][v][1] > 0
                       for v in s["tiles"][move[1]]])]
            if not targets:
                fail("levy trace did not reach a rival's town")
            index = targets[0]
        if phase == "robber-draw" and s["progressPlayed"] == "roving-levy":
            if not s.get("progressRandom"):
                fail("levy trace did not reach a sampled theft")
            reject_progress(city_progress,s,[["progress-draw"],s["progressRandom"][:]],scoped_runner,
                            "roving-levy",phase,"invalid progress entropy")
        if phase == "harbor-reply":
            reject_progress(city_progress,s,[["progress-reply",0,0],[]],scoped_runner,
                            "quayside-barter",phase,"stale or invalid progress decision")
        picked.append([phase, moves[index]])
        step(commands, s, index, extras)
    fail("progress did not complete")


def production(s, p, resource):
    numbers = [pip for i, (kind, pip) in enumerate(s["terrain"]) if kind == resource and
               any([s["sites"][v][0] == p and s["sites"][v][1] > 1 for v in s["tiles"][i]])]
    if not numbers:
        fail("placed city cannot obtain its early improvement good")
    pip = numbers[0]
    return [min(pip - 1, 6), max(pip - 6, 1), 4]


def open_ends(s, p):
    return {v: True for a, b, owner in s["roads"] if owner == p for v in [a,b] if not s["sites"][v][0]}


def placements(commands, s, resource, extras, rival_science, border, gain_kind, empty_barter=False):
    for _ in range(4 * (len(s["score"]) - 1)):
        menu, p = s["menu"], s["p"]
        index = 0
        if menu[0][0] == "city":
            kind = 0 if p == 2 and rival_science else resource
            matches = {v: True for i, tile in enumerate(s["terrain"]) if tile[0] == kind for v in s["tiles"][i]}
            choices = [i for i, move in enumerate(menu) if move[1] in matches]
            if p == 2 and empty_barter:
                productive = {v:True for i,tile in enumerate(s["terrain"]) if tile[0] in (0,1,5) for v in s["tiles"][i]}
                choices = [i for i, move in enumerate(menu) if move[1] not in productive]
            if not choices:
                fail("early improvement has no legal placement")
            index = choices[0]
        elif p == 1 and menu[0][0] == "settle" and gain_kind >= 0:
            beside = {v: True for i, tile in enumerate(s["terrain"]) if tile[0] == gain_kind for v in s["tiles"][i]}
            index = [i for i, move in enumerate(menu) if move[1] in beside][0]
        elif p == 2 and border and s["opening"] in (3,4):
            ends = open_ends(s, 1)
            if menu[0][0] == "settle":
                matches = {a:True for a,b in s["edges"] if b in ends}
                matches.update({b:True for a,b in s["edges"] if a in ends})
                index = [i for i, move in enumerate(menu) if move[1] in matches][0]
            else:
                index = [i for i, move in enumerate(menu) if move[1] in ends or move[2] in ends][0]
        step(commands, s, index, extras)
    same(s["opening"], 0)


def before(commands, s, extras):
    same([s["before"],s["progressPlayed"]], [True,""])
    choose(commands, s, ["wait"], extras)


def open_action(commands, s, dice, extras):
    before(commands, s, extras)
    command(commands, s, "roll", dice, extras)
    return unwind(commands, s, extras)


def build(commands, s, kind, extras):
    for i, m in enumerate(s["menu"]):
        if m[0] == kind:
            step(commands, s, i, extras)
            return True
    return False


def end(commands, s, extras):
    choose(commands, s, ["wait"], extras)
    unwind(commands, s, extras)


def replay(commands, s, extras):
    replayed = None
    for op, arg, witness in commands:
        replayed = standard_play(replayed, op, arg, ask, None, None, extras, CITY)
        if replayed["progressPhase"] or replayed.get("progressRandom"):
            replayed = json.decode(json.encode(replayed))
        same(state_digest(replayed), witness)
    same(json.encode(s), json.encode(replayed))


def card_order(catalog, id, track, deck_names):
    copies = [row[0] for row in catalog if row[2] == deck_names[track] for _ in range(row[3])]
    top = copies.index(id)
    return [top] + [i for i in range(len(copies)) if i != top]


def arming_border_response(commands, s, extras):
    starts = open_ends(s, 1)
    move = [m for m in s["menu"] if m[0] == "recruit" and m[1] in starts][0]
    local = [b if a == move[1] else a for a,b,p in s["roads"] if p == 2 and move[1] in (a,b)]
    if not local:
        fail("shared road endpoint has no retreat route")
    road = [m for m in s["menu"] if m[0] == "road" and any([v in m[1:] for v in local]) and
            any([not s["sites"][v][0] and v != move[1] for v in m[1:]])][0]
    choose(commands, s, road, extras)
    choose(commands, s, move, extras)


def clinic_upgrade(commands, s, extras):
    city = [m for m in s["menu"] if m[0] == "city"][0]
    same(s["bank"][1][3], 1)
    same(build(commands, s, "recruit", extras), True)
    same(s["bank"][1][3], 0)
    same(city in s["menu"], False)
    same(iron_permit(s, city), False)
    rates = s["market"]["rates"]
    command(commands,s,"market",["bank",s["market"]["rev"],[rates[0]]+[0]*8,[0,0,0,1]+[0]*5],extras)
    same(iron_permit(s, city), True)
    before_upgrade = s["bank"][1][:]
    choose(commands, s, city, extras)
    payment = [a-b for a,b in zip(before_upgrade, s["bank"][1])]
    same(payment, [0,2,0,1,1,0])
    return payment


def run_card(catalog, card, empty_barter=False):
    id, _, discipline, _, timing = card
    deck_names = ["science", "politics", "commerce"]
    track = deck_names.index(discipline)
    resource = [0,1,5][track]
    extras = [IRON] if id == "ward-clinic" else []
    orders = [list(range(18)) for _ in deck_names]
    orders[track] = card_order(catalog, id, track, deck_names)
    rival_science = id in ("quiet-inquiry", "tithe-audit", "tribute-feast")
    if rival_science:
        rival_card = "bastion-works" if id == "quiet-inquiry" else "public-archive"
        orders[0] = card_order(catalog, rival_card, 0, deck_names)
    commands = []
    s = command(commands, None, "start", ["expansion", "off", 2, "place", 30, ["center",0,-1], orders], extras)
    gain_kind = {"catchment":4,"quarry-charter":1}.get(id,-1)
    placements(commands, s, resource, extras, rival_science, id == "border-writ", gain_kind, empty_barter)
    income = production(s, 1, resource)
    open_action(commands, s, income, extras)
    reject_progress(city_progress,s,[["progress-play",id],[]],scoped_runner,id,"play","progress card unavailable")
    choose(commands, s, ["improve", track, 1], extras)
    if id in ("forge-tutors", "mustering-call"):
        same(build(commands, s, "recruit", extras), True)
    end(commands, s, extras)
    open_action(commands, s, production(s,2,0) if rival_science else [4,2,4], extras)
    if rival_science:
        choose(commands, s, ["improve", 0, 1], extras)
    if id == "pledge-levy":
        same(build(commands, s, "recruit", extras), True)
    if id == "border-writ":
        arming_border_response(commands, s, extras)
    end(commands, s, extras)
    if rival_science:
        open_action(commands, s, [2,2,1], extras)
        same(s["awards"], [2])
        end(commands, s, extras)
        open_action(commands, s, [4,2,4], extras)
        end(commands, s, extras)
    if id == "roving-levy":
        for _ in range(5):
            open_action(commands, s, [4,2,4], extras)
            end(commands, s, extras)
        open_action(commands, s, [3,2,4], extras)
        end(commands, s, extras)
        same([s["robberOnline"], s["p"]], [True,1])
    open_action(commands, s, [2,2,track + 1], extras)
    if 1 not in s["awards"]:
        fail("missing deck award for " + id)
    reactions = []
    payment = []
    metric = "progress.cards.played"
    if timing == "on-draw":
        same(s["revealed"][1], [id])
        same(s["score"][1], 1 + sum_sites(s,1))
        metric = "progress.cards.revealed"
    else:
        if timing == "before-roll":
            reject_progress(city_progress,s,[["progress-play",id],[]],scoped_runner,id,"play","progress card unavailable")
            end(commands, s, extras)
            open_action(commands, s, [4,2,4], extras)
            end(commands, s, extras)
        move = ["progress-play", id]
        if move not in s["menu"]:
            fail("earned card not playable: " + id)
        old_bank = s["bank"][1][:]
        old_goods = s["goods"][1][:]
        old_rival = s["bank"][2][:] + s["goods"][2][:]
        old_score = s["score"][1]
        old_roads = s["roads"][:]
        old_limit = s["limits"][1]
        old_terrain, old_odds = [row[:] for row in s["terrain"]], s["odds"][:]
        choose(commands, s, move, extras)
        same(s["progressPlayed"], id)
        reactions = unwind(commands, s, extras)
        if id == "dialwright":
            command(commands, s, "roll", [6,6,4], extras)
            same(s["dice"], [1,1,4])
        if id == "hoistwright":
            choose(commands, s, ["improve",1,1], extras)
            same(s["goods"][1][1], old_goods[1])
            same(s["levels"][1][1], 1)
        if id == "ward-clinic":
            payment = clinic_upgrade(commands, s, extras)
        if gain_kind >= 0 and s["bank"][1][gain_kind] <= old_bank[gain_kind]:
            fail("terrain grant produced no benefit")
        if id == "quiet-inquiry":
            same(reactions[-1], ["inquiry", ["progress-take-card", "bastion-works", 1]])
            same(s["progress"]["hands"][1], ["bastion-works"])
        if id == "border-writ" and (reactions[-1][0] != "retreat" or reactions[-1][1][1] < 0):
            fail("Border Writ did not find a legal retreat")
        if id in ("tithe-audit", "tribute-feast") and not any([r[0] in ("audit-take", "tribute") for r in reactions]):
            fail("rival did not provide the requested ordinary cards")
        if id in ("roving-levy", "guild-requisition", "bulk-requisition"):
            same(any([a > b for a,b in zip(old_rival, s["bank"][2] + s["goods"][2])]), True)
        if id == "market-steward":
            same(s["score"][1], old_score + 1)
        if id == "convoy-license":
            same(s["market"]["rates"][reactions[-1][1][1]], 2)
        if id == "bastion-works":
            same(s["limits"][1], old_limit + 2)
        if id == "paver-crews":
            same(len(s["roads"]), len(old_roads) + 2)
        if id == "right-of-way":
            same([phase for phase, _ in reactions], ["remove-road","road"])
        if id == "contour-survey":
            a,b = [entry[1][1] for entry in reactions]
            if old_terrain[a][1] == old_terrain[b][1]:
                fail("identical number swap is not a trace")
            old_terrain[a][1],old_terrain[b][1] = old_terrain[b][1],old_terrain[a][1]
            old_odds[a],old_odds[b] = old_odds[b],old_odds[a]
            same([s["terrain"],s["odds"]],[old_terrain,old_odds])
        if id == "seizure-order":
            outstanding = sum_cards(old_rival) // 2
            same(outstanding > 0, True)
            same(len(reactions),outstanding)
            same(sum_cards(s["bank"][2]+s["goods"][2]),sum_cards(old_rival)-outstanding)
        if id == "pledge-levy":
            _, lost_site, lost_id = reactions[1][1]
            _, new_site, rank = reactions[2][1]
            same(s["sites"][new_site],[1,0,[[s["serial"],rank]]])
            same(any([kid == lost_id for kid,_ in s["sites"][lost_site][2]]),False)
            same(s["serial"] > lost_id,True)
        if id == "forge-tutors":
            same(s["sites"][reactions[-1][1][1]][2][0][1], 2)
        if id == "mustering-call":
            same(s["progress"]["active"], {"1":True})
        if id == "quayside-barter":
            if empty_barter:
                same(reactions[1],["harbor-reply",["progress-pass"]])
                same([s["bank"][1],s["goods"][1],s["bank"][2]+s["goods"][2]],[old_bank,old_goods,old_rival])
            else:
                same(s["bank"][1][reactions[0][1][2]], old_bank[reactions[0][1][2]] - 1)
                good = reactions[1][1][1] - 6
                same(s["goods"][1][good], old_goods[good] + 1)
        same(s["cards"][1], int(id == "quiet-inquiry"))
    replay(commands, s, extras)
    return [id if not empty_barter else id + "-empty", timing, metric, len(commands), reactions, state_digest(commands), payment]


def sum_sites(s, seat):
    result = 0
    for owner, base, _ in s["sites"]:
        if owner == seat:
            result += base
    return result


def sum_cards(hand):
    total = 0
    for qty in hand:
        total += qty
    return total


def defence_trace():
    extras = [IRON]
    commands = []
    s = command(commands,None,"start",["expansion","off",3,"place",30,["center",0,-1],[list(range(18))]*3],extras)
    placements(commands,s,5,extras,False,False,-1)
    same(any([tile[0] == -1 for tile in s["terrain"]]),False)
    initial_scores = s["score"][:]
    paid = []
    awards = []
    for _ in range(7):
        turn,p = s["turn"],s["p"]
        if turn <= 2:
            open_action(commands,s,production(s,p,5),extras)
            same(build(commands,s,"recruit",extras),True)
            same(build(commands,s,"promote",extras),True)
            before_grain = s["bank"][p][4]
            same(build(commands,s,"activate",extras),True)
            same(s["bank"][p][4],before_grain-1)
            paid.append(p)
        else:
            outcomes = open_action(commands,s,[2,2,4],extras)
            if outcomes:
                awards.extend([phase for phase,_ in outcomes])
        if turn != 7:
            end(commands,s,extras)
    same([paid,awards,s["awards"],s["score"],s["progress"]["active"]],[[1,2],["reward","reward"],[1,2],initial_scores,{}])
    same([s["robberOnline"],s["robber"]],[True,-1])
    end(commands,s,extras)
    open_action(commands,s,[4,3,4],extras)
    same(s["robber"] >= 0,True)
    replay(commands,s,extras)
    return ["three-seat-defence",len(commands),paid,awards,state_digest(commands)]


CATALOG = city_progress(None, "catalog", None)
receipt = {"cards":[run_card(CATALOG,row) for row in CATALOG] +
                   [run_card(CATALOG,row,True) for row in CATALOG if row[0] == "quayside-barter"],
           "defence":defence_trace()}
