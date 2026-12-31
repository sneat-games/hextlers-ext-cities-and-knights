package city

import (
	"os"
	"os/exec"
	"regexp"
	"strings"
	"testing"
)

const classicFixture = progressFixture + `
def classic_fixture(bonus=False):
    s = fixture()
    s["classic"] = True
    if bonus:
        s["bonusCards"] = True
    city_setup(s)
    return s

def improve(s, m):
    s["goods"][s["p"]][m[1]] = m[2]
    if m not in city_offers(s) or not city_permit(s, m):
        fail("refused " + repr(m) + " of " + repr(city_offers(s)))
    city_apply(s, m)
`

// specscore:verifies feature/cities-and-knights#ac:metropolis
// specscore:verifies feature/cities-and-knights#ac:level-three
func TestClassicModel(t *testing.T) {
	compareModel(t, "classic", 194, classicFixture+`
def row(items):
    return " ".join([str(x).lower() for x in items])

def titles(target, holds, holder, free):
    result = title_result(target, holds, holder, free)
    # Compare the offers wherever a game can reach this case.
    if (holder == 0 and not holds) or (holder >= TITLE_LEVEL and (not holds or holder == target-1)):
        s = classic_fixture()
        s["sites"] = [[1,3,[]],[1,2 if free else 3,[]],[2,3 if holder and not holds else 2,[]]]
        s["metropolises"] = [-1,-1,-1]
        if holds or holder:
            s["metropolises"][0] = 0 if holds else 2
        s["levels"][1][0], s["goods"][1][0] = target-1, target
        s["levels"][2][0] = 0 if holds else holder
        moves = [m for m in city_offers(s) if m[0] == "improve" and m[1] == 0]
        want = [] if result == "blocked" else [["improve",0,target,1]] if result == "claim" else [["improve",0,target]]
        equal(moves, want)
        for m in [["improve",0,target]] + [["improve",0,target,v] for v in range(-1,4)]:
            equal(city_permit(s,m), m in want)
    return result

# A reward stops at the end of the supply.
capped = classic_fixture(True)
capped["bank"][2][0], capped["goods"][1][2] = 18, 1
city_apply(capped,["improve",2,1])
equal(capped["bank"][1],[1,0,0,0,0,0])

def compare():
    rows = [row(["title",t,h,n,f,titles(t,h,n,f)]) for t in range(1,6) for h in [False,True] for n in range(6) for f in [False,True]]
    for flag in [False,True]:
        for base in range(4):
            rows.append(row(["points",flag,base,base+title_points(flag,base)]))
        for bonus in [False,True]:
            for track in range(3):
                s = classic_fixture(bonus) if flag else fixture()
                s["goods"][1][track] = 1
                city_apply(s,["improve",track,1])
                equal([s["cityRules"]["reward"][track],s["bank"][1][2:]],[s["bank"][1][:2],[0]*4])
                equal(s["cityRules"]["unlock"],6 if flag else 2)
                rows.append(row(["reward",flag,bonus,track]+s["bank"][1][:2]))
    for level in range(6):
        for rate in range(2,5):
            s = classic_fixture()
            s["levels"][1][2] = level
            rates = call(s,"rates",[4,4,4,0,3,2]+[rate]*3)
            equal(rates[:6],[4,4,4,0,3,2])
            equal(rates[6:],[rates[6]]*3)
            rows.append(row(["rate",level,rate,rates[6]]))
    for alive in [False,True]:
        for level in range(6):
            for received in range(3):
                s = classic_fixture()
                s["score"][2] = int(alive)
                s["levels"][2][0] = level
                call(s,"relief",[0,1,received,1])
                rows.append(row(["relief",alive,level,received,s["progressPhase"] == "relief"]))
    return rows
rows = compare()
`)
}

// specscore:verifies feature/cities-and-knights#ac:metropolis
func TestMetropolisRace(t *testing.T) {
	evaluate(t, classicFixture+`
def check():
    s = classic_fixture()
    s["sites"][1][1], s["walls"][0], s["walls"][4] = 2, 1, 2
    equal([s["metropolises"],s["cityRules"]["reward"]],[[-1]*3,[[0,0]]*3])
    for level in range(1,4):
        improve(s,["improve",0,level])
    s["levels"][1][1] = 5
    equal([s["bank"][1],city_permit(s,["metropolis",0])],[[0]*6,False])

    # The first at level four chooses the city and pays only commodities.
    equal([m for m in city_offers(s) if m[:2] == ["improve",0]],[["improve",0,4,0],["improve",0,4,1]])
    improve(s,["improve",0,4,1])
    equal([s["metropolises"],s["sites"][0][1],s["sites"][1][1],s["bank"][1],s["goods"][1]],[[1,-1,-1],2,3,[0]*6,[0]*3])
    s["score"] = [0,5,2,2]
    call(s,"score")
    equal(s["score"],[0,6,2,2])

    # A second player at level four gets nothing, the first at level five takes it.
    s["p"], s["levels"][2] = 2, [3,0,0]
    improve(s,["improve",0,4])
    equal(s["metropolises"],[1,-1,-1])
    improve(s,["improve",0,5,4])
    equal([s["metropolises"],s["sites"][1][1],s["sites"][4][1],s["walls"][4]],[[4,-1,-1],2,3,2])

    # Now it is safe for ever, and a player without a spare city is refused.
    s["p"] = 1
    improve(s,["improve",0,5])
    equal(s["metropolises"],[4,-1,-1])
    s["levels"][1][2] = 3
    improve(s,["improve",2,4,0])
    equal(s["walls"][0],1)
    s["levels"][3], s["sites"][6][1], s["p"] = [0,3,0], 1, 3
    s["goods"][3][1] = 5
    equal([m for m in city_offers(s) if m[0] == "improve" and m[1] == 1],[])
    s["p"] = 2
    s["levels"][2][1], s["goods"][2][1] = 3, 4
    equal([m for m in city_offers(s) if m[0] == "improve" and m[1] == 1],[])
    equal(city_permit(s,["improve",1,4]) or city_permit(s,["improve",1,4,4]),False)

    # The holder needs no spare city for level five.
    s["p"] = 1
    s["sites"][1][1] = 1
    improve(s,["improve",2,5])
    equal(s["metropolises"],[4,-1,0])

    # The attack takes no city with a metropolis.
    s["barbarians"], s["progress"]["active"] = 6, {}
    s["sites"][6][1] = 2
    call(s,"roll",[1,1,4])
    equal([s["p"],s["progressPhase"],s["menu"]],[3,"pillage",[["progress-pillage",6]]])
    city_reconcile(s)
    equal(s["metropolises"],[4,-1,0])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:improvements
func TestClassicImprovementsPauseWithoutCity(t *testing.T) {
	evaluate(t, classicFixture+`
def check():
    s = classic_fixture()
    s["levels"][1], s["goods"][1], s["walls"][0] = [2,1,3], [5,5,5], 1
    s["barbarians"] = 6
    s["sites"][4][1], s["sites"][6][1] = 1, 1
    s["progress"]["active"] = {}
    s["sites"][3][2][0][1] = 0
    call(s,"roll",[1,6,4])
    equal([s["p"],s["progressPhase"]],[1,"pillage"])
    choose(s,["progress-pillage",0])
    equal([s["sites"][0][1],s["walls"][0],s["levels"][1],s["goods"][1]],[1,0,[2,1,3],[5,5,5]])
    for m in city_offers(s):
        if m[0] == "improve" and city_permit(s,m):
            fail("improvement without a city")
    equal(call(s,"rates",[4,4,4,0,4,4,4,4,4])[6:],[2,2,2])
    s["sites"][1][1] = 2
    equal(city_permit(s,["improve",0,3]),True)
    city_apply(s,["improve",0,3])
    equal([s["levels"][1],s["goods"][1]],[[3,1,3],[2,5,5]])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:level-three
func TestRelief(t *testing.T) {
	evaluate(t, classicFixture+`
def check():
    s = classic_fixture()
    s["p"], s["progress"]["owner"] = 2, 2
    s["levels"] = [[],[3,0,0],[5,0,0],[4,0,0]]
    # Clockwise from the roller. Seat three already received a card.
    call(s,"relief",[0,0,0,1])
    equal([s["p"],s["progressPhase"]],[2,"relief"])
    equal(s["menu"],[["progress-kind",k] for k in [0,1,2,4,5]]+[["progress-pass"]])
    choose(s,["progress-kind",4])
    s["bank"][3] = [19,0,18,0,18,0]
    equal([s["p"],s["progressPhase"],s["bank"][2]],[1,"relief",[0,0,0,0,1,0]])
    s["menu"] = progress_menu(s,None)
    # The supply is out of wood and grain.
    equal(s["menu"],[["progress-kind",k] for k in [1,2,5]]+[["progress-pass"]])
    choose(s,["progress-kind",5])
    equal([s["p"],s["progressPhase"],s["bank"][1]],[2,"",[0,0,0,0,0,1]])

    s["bank"][3] = [19]*6
    call(s,"relief",[0,0,1,1])
    equal(s["menu"],[["progress-pass"]])
    choose(s,["progress-pass"])
    equal([s["p"],s["progressPhase"]],[2,""])

    # A seat may decline while the supply has cards.
    s["bank"][2],s["bank"][3] = [0]*6,[0]*6
    call(s,"relief",[0,0,0,1])
    choose(s,["progress-pass"])
    equal([s["p"],s["progressPhase"],s["bank"][2]],[1,"relief",[0]*6])
    choose(s,s["menu"][0])

    # Released games have no such choice.
    s = fixture()
    s["levels"][1] = [5,5,5]
    call(s,"relief",[0,0,0,0])
    equal([s["progressPhase"],"metropolises" in s,call(s,"rates",[4]*9)],["",False,[4]*9])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:card-effects
func TestBarterOffers(t *testing.T) {
	evaluate(t, classicFixture+`
def stocked(s):
    s["bank"][1], s["goods"][2], s["goods"][3] = [0,4,0,0,0,0], [2,0,0], [2,0,0]
    return s

def offers(s):
    seats = []
    for _ in range(2):
        play(s,"quayside-barter")
        for _ in range(3):
            if s["progressPhase"] != "harbor" or s["menu"][1:] in ([],[["progress-later"]]):
                break
            seats.append(s["menu"][1][1])
            choose(s,s["menu"][1])
            choose(s,s["menu"][0])
        if s["progressPhase"]:
            choose(s,["progress-pass"])
    return seats, s["goods"][1][0]

def later():
    s = stocked(classic_fixture())
    play(s,"quayside-barter")
    equal([s["menu"][0],s["menu"][-1]],[["progress-pass"],["progress-later"]])
    choose(s,["progress-offer",2,1])
    choose(s,s["menu"][0])
    choose(s,["progress-later"])
    grant(s,1,"quayside-barter")
    equal([s["p"],s["progressPhase"],call(s,"choices")],[1,"",[["progress-barter"]]])
    s["bank"][1][1] = 0
    equal(call(s,"choices"),[])
    s["bank"][1][5] = 1
    choose(s,["progress-barter"])
    equal([s["progressPhase"],s["menu"]],["harbor",[["progress-pass"],["progress-offer",3,5],["progress-later"]]])
    choose(s,["progress-pass"])
    # The pass gave up the rest, so the second copy is free again.
    equal(call(s,"choices"),[["progress-play","quayside-barter"]])
    choose(s,["progress-play","quayside-barter"])
    equal([m[1] for m in s["menu"][1:-1]],[2,3])
    choose(s,["progress-later"])
    call(s,"end")
    equal(["barterOpen" in s["progress"],call(s,"choices")],[False,[]])

equal(offers(stocked(classic_fixture())),([2,3,2,3],4))
equal(offers(stocked(fixture())),([2,3],2))
later()
`)
}

// specscore:verifies feature/cities-and-knights#ac:level-three
// specscore:verifies feature/cities-and-knights#ac:card-effects
func TestClassicTurnModel(t *testing.T) {
	compareModel(t, "classic-turns", 881, classicFixture+`
def row(items):
    return " ".join([str(x).lower() for x in items])

def due_state(roller, mask):
    s = classic_fixture()
    s["p"], s["progress"]["owner"] = roller, roller
    for seat in [1,2,3]:
        s["levels"][seat][0] = 3
    call(s,"relief",[0]+[1-(mask >> i)%2 for i in range(3)])
    return s

def order(roller, mask):
    s = due_state(roller,mask)
    seats = []
    for _ in range(3):
        if s["progressPhase"] == "relief":
            seats.append(s["p"])
            choose(s,s["menu"][0])
    equal([s["progressPhase"],s["p"]],["",roller])
    return seats

def relief_menu(iron, mask):
    s = classic_fixture()
    s["market"]["kinds"] = [0,2,1,4,5]+([3] if iron else [])+[6,7,8]
    s["levels"][1][0] = 3
    s["bank"][2] = [19 if (mask >> k)%2 else 18 for k in range(6)]
    call(s,"relief",[0,0,1,1])
    equal([m[0] for m in s["menu"]],["progress-kind"]*(len(s["menu"])-1)+["progress-pass"])
    return ",".join([str(m[1]) if len(m) > 1 else "pass" for m in s["menu"]])

def relief_run(left):
    s = classic_fixture()
    s["market"]["kinds"] = [0,2,1,4,5,6,7,8]
    s["p"], s["progress"]["owner"] = 2, 2
    s["bank"] = [[],[19,0,0,0,0,0],[0,19,0,0,19-left,0],[0,0,19,19,0,19]]
    for seat in [1,2,3]:
        s["levels"][seat][0] = 3
    call(s,"relief",[0]*4)
    taken = []
    for _ in range(3):
        m = s["menu"][0]
        taken.append("%d:%s" % (s["p"],"pass" if m == ["progress-pass"] else m[1]))
        choose(s,m)
    return ",".join(taken)

def merchant(flag, kind, beside):
    s = classic_fixture() if flag else fixture()
    s["terrain"][4] = [kind,0 if kind < 0 else 9]
    s["tiles"][4] = [0] if beside else [9]
    play(s,"market-steward")
    move = ["progress-merchant",4]
    allowed = move in s["menu"]
    if allowed:
        choose(s,move)
        equal([s["merchant"],s["merchantSeat"]],[4,1])
        s["levels"][1][2] = 0
        equal(call(s,"rates",[4]*9),[2 if k == kind else 4 for k in range(9)])
    return allowed

def open_cities(s):
    # Nobody defends, so every seat with an ordinary city must choose one.
    s = json.decode(json.encode(s))
    s["p"], s["progress"]["owner"], s["barbarians"] = 1, 1, 6
    call(s,"roll",[1,6,4])
    found = {1:[],2:[]}
    for _ in range(2):
        if s["progressPhase"] == "pillage":
            found[s["p"]] = [m[1] for m in s["menu"]]
            choose(s,s["menu"][0])
    equal(s["progressPhase"],"")
    return [found[1],found[2]]

def pillage(old, other, new):
    s = classic_fixture()
    bases = [2,other] if old < 0 else [3 if i == old else other for i in range(2)]
    s["sites"] = [[1,bases[0],[]],[1,bases[1],[]],[2,2,[]],[2,2,[]]] + [[0,0,[]] for _ in s["sites"][4:]]
    s["score"], s["p"], s["metropolises"] = [0,3,4,0], 2, [old,-1,-1]
    level = 4 if old < 0 else 5
    s["levels"] = [[],[0 if old < 0 else 4,0,0],[level-1,0,0],[0,0,0]]
    before = open_cities(s)
    improve(s,["improve",0,level,new])
    return before + open_cities(s)

def barter_state(stock):
    s = classic_fixture()
    s["bank"][1], s["goods"][2], s["goods"][3] = [0,stock,0,0,0,0], [19,0,0], [0,0,0]
    grant(s,1,"quayside-barter")
    grant(s,1,"quayside-barter")
    return s

NAMES = {"progress-pass":"pass","progress-later":"later","progress-barter":"reopen","progress-play":"play"}

def barter_moves(s):
    if s["progressPhase"]:
        equal([s["p"],s["progressPhase"]],[1,"harbor"])
        return ["offer%d" % m[1] if m[0] == "progress-offer" else NAMES[m[0]] for m in s["menu"]]
    return ([NAMES[m[0]] for m in call(s,"choices")] + ([] if any(s["bank"][1]) else ["gain"]) +
            (["oust"] if s["score"][3] else []) + ["finish"])

def barter_step(s, name):
    if name == "gain":
        s["bank"][1][1] = 1
    elif name == "oust":
        s["score"][3] = 0
    elif name.startswith("offer"):
        choose(s,["progress-offer",int(name[5:]),1])
        choose(s,s["menu"][0])
    elif name == "play":
        choose(s,["progress-play","quayside-barter"])
    else:
        choose(s,[{"pass":"progress-pass","later":"progress-later","reopen":"progress-barter"}[name]])

def barter_rows(stock):
    rows, todo = [], [(str(stock),barter_state(stock),7)]
    # Depth first, in the order of the menu.
    for _ in range(100000):
        if not todo:
            return rows
        path, s, depth = todo.pop()
        names = barter_moves(s)
        rows.append(row(["barter",path,len(s["progress"]["hands"][1]),s["bank"][1][1],
                         s["progress"].get("barterOpen",False),",".join(names)]))
        if depth > 1:
            for name in reversed(names):
                if name != "finish":
                    after = json.decode(json.encode(s))
                    barter_step(after,name)
                    todo.append((path+"/"+name,after,depth-1))
        done = json.decode(json.encode(s))
        if not done["progressPhase"]:
            call(done,"end")
            equal(["barterOpen" in done["progress"],done["progress"]["harborUsed"]],[False,[]])
    fail("too many barter paths")

def compare():
    rows = [row(["order",r,m,order(r,m)]) for r in [1,2,3] for m in range(8)]
    rows.extend([row(["menu",i,m,relief_menu(i,m)]) for i in [False,True] for m in range(64)])
    rows.extend([row(["run",n,relief_run(n)]) for n in range(4)])
    rows.extend([row(["merchant",f,k,b,merchant(f,k,b)]) for f in [False,True] for k in range(-1,6) for b in [False,True]])
    rows.extend([row(["pillage",old,other,new,pillage(old,other,new)]) for old in [-1,0,1] for other in [1,2] for new in [2,3]])
    for track in range(3):
        for held in range(16,20):
            s = classic_fixture(True)
            s["bank"][2][0], s["bank"][3][1], s["goods"][1][track] = held, held, 1
            city_apply(s,["improve",track,1])
            rows.append(row(["clamp",track,held]+s["bank"][1][:2]))
    for a in [1,2]:
        for b in [1,2]:
            for level in range(3):
                for goods in range(4):
                    s = classic_fixture()
                    s["sites"][0][1], s["sites"][1][1] = a, b
                    s["levels"][1][0], s["goods"][1][0] = level, goods
                    rows.append(row(["pause",a,b,level,goods,city_permit(s,["improve",0,level+1])]))
    for base in range(4):
        s = classic_fixture()
        s["sites"][0][1], s["metropolises"] = base, [-1,0,-1]
        city_reconcile(s)
        equal([s["metropolises"][0],s["metropolises"][2]],[-1,-1])
        rows.append(row(["title-site",base,s["metropolises"][1] == 0]))
    for stock in range(3):
        rows.extend(barter_rows(stock))
    return rows
rows = compare()
`)
}

// specscore:verifies feature/cities-and-knights#ac:metropolis
// specscore:verifies feature/cities-and-knights#ac:level-three
// Every theorem of the namespace may use only Lean's three standard axioms.
func TestClassicProofs(t *testing.T) {
	source, err := os.ReadFile("packs/cities-and-knights/Develop.lean")
	if err != nil {
		t.Fatal(err)
	}
	_, rest, _ := strings.Cut(string(source), "\nnamespace Classic\n")
	body, _, found := strings.Cut(rest, "\nend Classic\n")
	names := regexp.MustCompile(`(?m)^theorem (\w+)`).FindAllStringSubmatch(body, -1)
	if !found || len(names) != 24 {
		t.Fatalf("expected 24 theorems, got %v", names)
	}
	checks := ""
	for _, name := range names {
		checks += "\n#print axioms Classic." + name[1]
	}
	command := exec.Command("lean", "-DwarningAsError=true", "--stdin")
	command.Stdin = strings.NewReader(string(source) + checks + "\n")
	out, err := command.CombinedOutput()
	if err != nil {
		t.Fatalf("%v\n%s", err, out)
	}
	for _, name := range names {
		pattern := `'Classic\.` + name[1] + `' (does not depend on any axioms|depends on axioms: \[((propext|Classical\.choice|Quot\.sound)(, )?)+\])\n`
		if !regexp.MustCompile(pattern).Match(out) {
			t.Fatalf("unexpected axioms of %s in\n%s", name[1], out)
		}
	}
}

// specscore:verifies feature/cities-and-knights#ac:points
func TestPointsModel(t *testing.T) {
	compareModel(t, "points", 2*6*3*3*2, classicFixture+`
def run():
    rows = []
    for rules in [False,True]:
        for homes in [[],[1],[2],[3],[1,2,3],[3,3]]:
            for revealed in [0,1,2]:
                for defence in [0,1,6]:
                    for merchant in [1,2]:
                        s = fixture()
                        if rules:
                            s["classic"] = True
                        s["sites"] = [[1,base,[]] for base in homes]+[[2,1,[]],[0,0,[]]]
                        s["score"] = [0,sum_of(homes),1,0]
                        s["revealed"][1] = ["civic-charter"]*revealed
                        s["progress"]["defence"][1],s["merchantSeat"] = defence,merchant
                        call(s,"score")
                        equal(s["score"][2:],[1+int(merchant == 2),0])
                        rows.append("%s %s %d %d %d %d" % (str(rules).lower(),homes,revealed,defence,merchant,s["score"][1]))
    return rows

def sum_of(values):
    total = 0
    for n in values:
        total += n
    return total
rows = run()
`)
}

// specscore:verifies feature/cities-and-knights#ac:discounts
func TestDiscountCopies(t *testing.T) {
	compareModel(t, "discounts", 2*3*4, classicFixture+`
def improvements(rules,copies,purchases):
    s = classic_fixture() if rules else fixture()
    for _ in range(copies):
        play(s,"hoistwright")
    s["goods"][1] = [20,20,20]
    out = []
    for target in range(1,purchases+1):
        before = s["goods"][1][1]
        city_apply(s,["improve",1,target])
        out.append(before-s["goods"][1][1] < target)
    call(s,"end")
    equal(s["progress"]["crane"],0)
    return out

def upgrades(rules,copies,purchases):
    s = classic_fixture() if rules else fixture()
    for _ in range(copies):
        play(s,"ward-clinic")
    out = []
    for _ in range(purchases):
        price = call(s,"price",[["city",1],[0,3,0,1,2,0]])
        out.append(price == [0,2,0,1,1,0])
        if not out[-1]:
            equal(price,[0,3,0,1,2,0])
        call(s,"applied",["city",1])
    call(s,"end")
    equal(s["progress"]["clinic"],[])
    return out

def compare():
    rows = []
    for rules in [False,True]:
        for copies in range(3):
            for purchases in range(4):
                got = improvements(rules,copies,purchases)
                equal(upgrades(rules,copies,purchases),got)
                rows.append("["+", ".join([str(n).lower() for n in got])+"]")
    return rows
rows = compare()
`)
}
