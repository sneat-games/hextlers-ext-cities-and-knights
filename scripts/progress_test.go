package city

import (
	"encoding/json"
	"fmt"
	"os"
	"strings"
	"testing"

	starjson "go.starlark.net/lib/json"
	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

const progressFixture = `
def equal(actual, expected):
    if actual != expected:
        fail("got " + repr(actual) + ", expected " + repr(expected))

def fixture():
    s = {
        "p": 1, "score": [0,3,2,2], "serial": 30, "die": 9, "before": False, "menu": [], "awards": [],
        "sites": [[1,2,[]],[1,1,[]],[0,0,[]],[1,0,[[10,1]]],[2,2,[]],[2,0,[[20,2]]],
                  [3,2,[]],[3,0,[[30,1]]],[0,0,[]],[0,0,[]],[0,0,[]]],
        "edges": [[0,2],[0,3],[1,2],[2,5],[2,9],[3,8],[4,5],[5,8],[6,7],[7,10],[8,9],[9,10]],
        "roads": [[0,3,1],[2,5,1],[4,5,2],[5,8,2],[6,7,3]], "stock": [0,13,13,14],
        "tiles": [[0,1,4,6],[0,2,3],[1,3,7],[2,4,6],[9,10],[0,1,8],[4,5,6],[0,6,9]],
        "terrain": [[4,4],[1,9],[0,5],[5,8],[-1,0],[4,10],[2,3],[1,6]],
        "bank": [[],[0]*6,[0]*6,[0]*6], "cost": {},
        "market": {"kinds": [0,1,2,4,5,6,7,8]},
    }
    city_setup(s)
    city_progress(s, "init", [list(range(18))] * 3)
    return s

def grant(s, p, id):
    deck = progress_deck(id)
    code = PROGRESS_TYPES[deck].index(id)
    s["progress"]["decks"][deck].remove(code)
    s["progress"]["hands"][p].append(id)
    s["cards"][p] += 1

def play(s, id):
    grant(s, s["p"], id)
    choose(s, ["progress-play", id])

def choose(s, move, samples=[]):
    city_progress(s, "step", [move, samples])

def call(s, op, arg=None):
    return city_progress(s, op, arg)

def cards(s):
    all_cards = [PROGRESS_TYPES[i][code] for i,d in enumerate(s["progress"]["decks"]) for code in d]
    for key in [s["progress"]["hands"],s["revealed"]]:
        for row in key:
            all_cards.extend(row)
    return sorted(all_cards)
`

// specscore:verifies feature/cities-and-knights#ac:progress-decks
func TestProgressCatalog(t *testing.T) {
	compareModel(t, "progress-catalog", 25, `
rows = ["|".join([str(x) for x in card]) for card in city_progress(None, "catalog", None)]
`)
	var manifest struct {
		Cards []struct {
			ID, Name, Deck string
			Copies         int
			Timing         string
		} `json:"progressCards"`
	}
	raw, err := os.ReadFile("packs/cities-and-knights/manifest.json")
	if err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(raw, &manifest); err != nil {
		t.Fatal(err)
	}
	if len(manifest.Cards) != 25 {
		t.Fatalf("expected 25 declarations, got %d", len(manifest.Cards))
	}
	rows := evaluate(t, `rows = ["|".join([str(x) for x in card]) for card in PROGRESS_CATALOG]`)["rows"].(*starlark.List)
	for i, card := range manifest.Cards {
		want := fmt.Sprintf("%s|%s|%s|%d|%s", card.ID, card.Name, card.Deck, card.Copies, card.Timing)
		got, _ := starlark.AsString(rows.Index(i))
		if got != want {
			t.Fatalf("manifest row %d: Starlark %s vs manifest %s", i, got, want)
		}
	}
}

// specscore:verifies feature/cities-and-knights#ac:progress-decks
// specscore:verifies feature/cities-and-knights#ac:defence-progress
func TestProgressModel(t *testing.T) {
	compareModel(t, "progress", 668, progressFixture+`
def row(items):
    return " ".join([str(item).lower() for item in items])

def compare():
    rows = []
    for red in range(1,7):
        for level in range(6):
            for score in range(2):
                rows.append(row(["eligible",red,level,score,progress_eligible(score,level,red)]))
    for held in range(8):
        for timing, id in [("empty",None),("before-roll","dialwright"),("action","hoistwright"),("on-draw","public-archive")]:
            s = fixture()
            s["progress"]["hands"][1] = ["ward-clinic"] * held
            s["cards"][1], s["revealed"][1] = held, ["civic-charter","public-archive"]
            s["progress"]["decks"][0] = [PROGRESS_TYPES[0].index(id)] if id else []
            progress_draw(s, 1, 0)
            count, points = s["cards"][1], len(s["revealed"][1])
            rows.append(row(["draw",held,timing,count,points,max(0,count-PROGRESS_CAP)]))
    for n in range(5):
        for stock in range(15,21):
            s = fixture()
            s["tiles"], s["terrain"] = [[0,1]] * n, [[4,4]] * n
            s["bank"][2][4] = stock
            play(s,"catchment")
            rows.append(row(["supply",n,stock,s["bank"][1][4]]))
    for rank in range(1,4):
        for stock in range(3):
            for politics in range(5):
                for promoted in [False,True]:
                    s = fixture()
                    s["sites"][3][2][0][1] = rank
                    s["sites"][0][2] = [[40+i,rank+1] for i in range(stock)]
                    s["levels"][1][1] = politics
                    s["progress"]["promoted"] = [10] if promoted else []
                    rows.append(row(["promotion",rank,stock,politics,promoted,progress_promote(s,1,3,10)]))
    for a in range(4):
        for b in range(3):
            for c in range(3):
                for sample in range(a+b+c+1):
                    selected = progress_pick([a,b,c],sample)
                    rows.append(row(["sample",a,b,c,sample,9 if selected < 0 else selected]))
    for a in range(4):
        for b in range(4):
            for threat in range(6):
                s = fixture()
                s["score"] = [0,1,1]
                s["sites"] = [[1,0,[[10,a]]],[2,0,[[20,b]]]] + [[1,2,[]]] * threat
                s["progress"]["active"] = {"10":True,"20":True}
                s["barbarians"] = 6
                progress_attack(s)
                points = s["progress"]["defence"]
                leader = points.index(1) if 1 in points else 0
                leaders = [leader] if leader else [p for phase,p,_ in s["progress"]["queue"] if phase == "reward"]
                rows.append(row(["defence",a,b,threat,leaders,leader]))
    for home in range(4):
        for rank in range(1,4):
            for activated in [False,True]:
                s = fixture()
                s["score"] = [0,1,1]
                s["sites"] = [[1,home,[[10,rank]]]] + [[2,2,[]]]*rank
                s["progress"]["active"] = {"10":True} if activated else {}
                ready = knight_ready(s,0,10)
                s["barbarians"] = 6
                strength = progress_total([n for v,kid,n in progress_units(s,1) if knight_ready(s,v,kid)])
                progress_attack(s)
                # The rank matches the cities of seat two, unless this home is one more.
                equal(s["progress"]["defence"][1],int(ready and home < 2))
                rows.append(row(["knight",home,rank,activated,ready,strength,knight_ready(s,0,10)]))
    for kind in range(7):
        for pip in range(13):
            rows.append(row(["number",kind,pip,progress_eligible_number(-1 if kind == 6 else kind,pip)]))
    for degree in range(4):
        for occupied in [False,True]:
            rows.append(row(["endpoint",degree,occupied,progress_open_end(degree,occupied)]))
    for score in range(1,4):
        for target in range(1,4):
            for held in range(7):
                rows.append(row(["debt",score,target,held,progress_debt("seizure",score,target,held),progress_debt("tribute",score,target,held)]))
    return rows
rows = compare()
`)
}

// specscore:verifies feature/cities-and-knights#ac:progress-decks
func TestProgressLifecycle(t *testing.T) {
	evaluate(t, progressFixture+`
def check():
    s = fixture()
    identity = [deck[:] for deck in s["progress"]["decks"]]
    call(s,"init",[list(range(17,-1,-1)),list(range(18)),list(range(1,18))+[0]])
    p = s["progress"]
    equal(p["decks"],[identity[0][::-1],identity[1],identity[2][1:]+identity[2][:1]])
    all_cards = cards(s)
    equal([len(d) for d in p["decks"]],[18,18,18])
    call(s,"begin")
    equal(s["menu"],[["wait"]])
    choose(s,["wait"])
    equal(s["before"],False)

    s["levels"][1],s["levels"][2],s["levels"][3] = [1,0,0],[1,0,0],[1,0,0]
    for id in ["dialwright","dialwright","catchment","quarry-charter"]:
        grant(s,2,id)
    call(s,"roll",[5,2,1])
    equal([s["p"],s["progressPhase"],s["awards"],s["cards"],s["revealed"][1]],
          [2,"discard",[1,2],[0,0,5,0],["public-archive"]])
    choose(s,["progress-discard","dialwright"])
    equal([s["p"],s["awards"],s["cards"]],[1,[1,2,3],[0,0,4,1]])
    equal(p["decks"][0][-1],PROGRESS_TYPES[0].index("dialwright"))
    equal(cards(s),all_cards)

    for id in ["hoistwright","bastion-works","paver-crews","contour-survey","bulk-requisition"]:
        grant(s,1,id)
    equal(len(call(s,"choices")),5)
    call(s,"end")
    equal([s["p"],s["progressPhase"]],[1,"discard"])
    choose(s,["progress-discard","bulk-requisition"])
    call(s,"end")
    equal(p["decks"][2][-1],PROGRESS_TYPES[2].index("bulk-requisition"))
    choose(s,["progress-play","hoistwright"])
    equal(p["decks"][0][-1],PROGRESS_TYPES[0].index("hoistwright"))
    equal(s["cards"],[0,3,4,1])
    equal(cards(s),all_cards)
    call(s,"finish",2)
    equal(s["cards"],[0,3,0,1])
    equal(cards(s),all_cards)

    s = fixture()
    s["progress"]["decks"][2] = []
    s["levels"][1][2] = 5
    call(s,"roll",[6,6,3])
    equal([s["awards"],s["cards"]],[[],[0,0,0,0]])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:progress-decks
func TestProgressRecycleOrderSurvivesRestore(t *testing.T) {
	thread := &starlark.Thread{Name: "progress restore"}
	thread.SetMaxExecutionSteps(2_000_000)
	pack, err := starlark.ExecFileOptions(&syntax.FileOptions{}, thread, "packs/cities-and-knights/develop.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	pack["json"] = starjson.Module
	_, err = starlark.ExecFileOptions(&syntax.FileOptions{}, thread, "progress_restore.star", progressFixture+`
def returned(s, order):
    call(s,"end")
    for id in order:
        choose(s,["progress-discard",id])
    call(s,"end")
    return json.decode(json.encode(s))

def check():
    s = fixture()
    s["score"].append(2)
    s["bank"].append([0]*6)
    city_setup(s)
    call(s,"init",[list(range(18))]*3)
    initial = cards(s)
    science = s["progress"]["decks"][0]
    archive = science.pop()
    science.insert(0,archive)
    progress_draw(s,1,0)
    for i, code in enumerate(science[:]):
        grant(s,1 if i < 6 else 2+(i-6)//4,PROGRESS_TYPES[0][code])
    equal([len(science),s["cards"]],[0,[0,6,4,4,3]])
    s["levels"][1][0] = 1
    base = json.encode(s)
    first = returned(json.decode(base),["dialwright","hoistwright"])
    second = returned(json.decode(base),["hoistwright","dialwright"])
    equal(first["sites"],second["sites"])
    equal(first["cards"],second["cards"])
    equal(first["progress"]["hands"],second["progress"]["hands"])
    equal(sorted(first["progress"]["decks"][0]),sorted(second["progress"]["decks"][0]))
    equal(len(initial),54)
    for restored, id in [(first,"dialwright"),(second,"hoistwright")]:
        call(restored,"roll",[5,2,1])
        equal(restored["awards"],[1])
        equal(restored["progress"]["hands"][1][-1],id)
        equal(cards(restored),initial)
check()
`, pack)
	if err != nil {
		t.Fatal(err)
	}
}

// specscore:verifies feature/cities-and-knights#ac:card-effects
func TestProgressScience(t *testing.T) {
	evaluate(t, progressFixture+`
def check():
    s = fixture()
    grant(s,1,"dialwright")
    call(s,"begin")
    equal(s["menu"],[["wait"],["progress-play","dialwright"]])
    choose(s,["progress-play","dialwright"])
    choose(s,["progress-die",3])
    choose(s,["progress-die",5])
    equal([s["before"],call(s,"dice",[1,2,6])],[False,[3,5,6]])
    call(s,"roll",[3,5,6])
    equal(call(s,"dice",[1,2,6]),[1,2,6])

    s = fixture()
    play(s,"hoistwright")
    play(s,"hoistwright")
    equal(city_permit(s,["improve",0,1]),True)
    city_apply(s,["improve",0,1])
    equal([s["goods"][1][0],s["levels"][1][0]],[0,1])
    equal(city_permit(s,["improve",1,1]),False)

    play(s,"bastion-works")
    choose(s,["progress-wall",0])
    equal([s["walls"][0],s["bank"][1][2]],[1,0])
    play(s,"contour-survey")
    s["robber"] = 0
    choose(s,["progress-number",0])
    equal(["progress-number",3] in s["menu"],False)
    choose(s,["progress-number",1])
    equal([s["terrain"][0][1],s["terrain"][1][1],s["robber"]],[9,4,0])

    s = fixture()
    s["bank"][2][4],s["bank"][2][1] = 17,18
    play(s,"catchment")
    play(s,"quarry-charter")
    equal([s["bank"][1][4],s["bank"][1][1]],[2,1])
    s["bank"][2][4] = 0
    play(s,"catchment")
    equal(s["bank"][1][4],6)

    play(s,"ward-clinic")
    play(s,"ward-clinic")
    price = [0,3,0,0,2,0]
    equal(call(s,"price",[["city",1],price]),[0,2,0,0,1,0])
    equal(call(s,"price",[["city",1],[0,3,0,1,2,0]]),[0,2,0,1,1,0])
    call(s,"applied",["city",1])
    equal(call(s,"price",[["city",1],price]),price)

    play(s,"paver-crews")
    choose(s,["progress-build",0,2])
    choose(s,["progress-build",2,9])
    equal([s["roads"][-2:],s["stock"][1],s["bank"][1][0]],[[[0,2,1],[2,9,1]],11,0])

    s["sites"][8] = [1,0,[[31,1]]]
    play(s,"forge-tutors")
    choose(s,["progress-promote",3,10])
    equal(["progress-promote",3,10] in s["menu"],False)
    choose(s,["progress-promote",8,31])
    equal([s["sites"][3][2],s["sites"][8][2],s["cards"][1]],[[[10,2]],[[31,2]],0])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:card-effects
func TestProgressContourOnPlacedIsland(t *testing.T) {
	thread := &starlark.Thread{Name: "placed contour survey"}
	thread.SetMaxExecutionSteps(2_000_000)
	pack, err := starlark.ExecFileOptions(&syntax.FileOptions{}, thread, "packs/cities-and-knights/develop.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	standard, err := starlark.ExecFileOptions(&syntax.FileOptions{}, thread, "packs/standard/standard.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	iron, err := starlark.ExecFileOptions(&syntax.FileOptions{}, thread, "packs/iron-world/iron.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"setup", "produce", "offers", "permit", "apply"} {
		pack["iron_"+name] = iron[name]
	}
	pack["standard_play"] = standard["play"]
	_, err = starlark.ExecFileOptions(&syntax.FileOptions{}, thread, "placed_contour.star", progressFixture+`
CITY = {"setup":city_setup,"produce":city_produce,"event":city_event,"limit":city_limit,
        "permit":city_permit,"offers":city_offers,"apply":city_apply,"reconcile":city_reconcile}
IRON = {"id":"iron-world","setup":iron_setup,"produce":iron_produce,
        "offers":iron_offers,"permit":iron_permit,"apply":iron_apply}

def ask(action,*args):
    return action == "develop" and propose(*args) == "developed"

def same_odds(s):
    expected = [6-abs(7-pip) if pip else 0 for _,pip in s["terrain"]]
    if s["odds"] != expected:
        fail("tile odds diverged after Contour Survey")

def check(extras):
    s = standard_play(None,"start",["expansion","off",3,"place",30,["corner",0,-1]],ask,None,None,extras,CITY)
    for _ in range(12):
        s = standard_play(s,"step",0,ask,None,None,extras,CITY)
    equal(s["opening"],0)
    s = standard_play(s,"roll",[2,2,1],ask,None,None,extras,CITY)
    city_progress(s,"init",[list(range(18))]*3)
    same_odds(s)
    before = s["odds"][:]
    first = progress_pips(s)[0]
    second = [i for i in progress_pips(s,first) if before[i] != before[first]][0]
    kinds = [tile[0] for tile in s["terrain"]]
    s["robber"] = first
    play(s,"contour-survey")
    mountains = [i for i,tile in enumerate(s["terrain"]) if tile == [3,7]]
    equal(len(mountains),int(bool(extras)))
    for i in mountains:
        equal(["progress-number",i] in s["menu"],False)
    choose(s,["progress-number",first])
    for i in mountains:
        equal(["progress-number",i] in s["menu"],False)
    choose(s,["progress-number",second])
    same_odds(s)
    before[first],before[second] = before[second],before[first]
    equal([s["odds"],s["robber"],[tile[0] for tile in s["terrain"]]],[before,first,kinds])
    for i in mountains:
        equal([s["terrain"][i],s["odds"][i]],[[3,7],6])
check([])
check([IRON])
`, pack)
	if err != nil {
		t.Fatal(err)
	}
}

// specscore:verifies feature/cities-and-knights#ac:card-effects
func TestProgressCommerce(t *testing.T) {
	evaluate(t, progressFixture+`
def check():
    s = fixture()
    s["bank"][1][0],s["goods"][2][1] = 3,1
    play(s,"quayside-barter")
    choose(s,["progress-offer",2,0])
    equal([s["p"],s["menu"]],[2,[["progress-reply",7,0]]])
    choose(s,["progress-reply",7,0])
    equal([s["bank"][1][0],s["bank"][2][0],s["goods"][1][1]],[2,1,1])
    equal(["progress-offer",2,0] in s["menu"],False)
    choose(s,["progress-offer",3,0])
    equal([s["p"],s["progressPhase"],s["menu"]],[3,"harbor-reply",[["progress-pass"]]])
    choose(s,["progress-pass"])
    equal([s["bank"][1][0],s["p"],s["progressPhase"]],[2,1,""])

    s["score"][2],s["goods"][2][2] = 4,1
    play(s,"tithe-audit")
    choose(s,["progress-seat",2])
    equal(s["menu"],[["progress-take",0,1],["progress-take",8,1]])
    choose(s,["progress-take",0,1])
    choose(s,["progress-take",8,1])
    equal([s["bank"][1][0],s["goods"][1][2]],[3,1])

    play(s,"market-steward")
    choose(s,["progress-merchant",1])
    equal([s["merchant"],s["merchantSeat"]],[1,1])
    call(s,"score")
    equal(s["score"],[0,4,4,2])
    rates = [4]*9
    equal(call(s,"rates",rates),[4,2,4,4,4,4,4,4,4])
    play(s,"convoy-license")
    choose(s,["progress-kind",7])
    equal(call(s,"rates",rates),[4,2,4,4,4,4,4,2,4])
    call(s,"end")
    equal(call(s,"rates",rates),[4,2,4,4,4,4,4,4,4])
    s["p"] = 2
    call(s,"begin")
    choose(s,["wait"])
    play(s,"market-steward")
    choose(s,["progress-merchant",0])
    s["score"] = [0,3,2,2]
    call(s,"score")
    equal([s["score"],call(s,"rates",rates)],[[0,3,3,2],[4,4,4,4,2,4,4,4,4]])
    s["p"] = 1
    call(s,"begin")
    choose(s,["wait"])

    s["bank"][2][4],s["bank"][3][4] = 3,1
    s["goods"][2][0],s["goods"][3][0] = 2,1
    play(s,"bulk-requisition")
    choose(s,["progress-kind",4])
    play(s,"guild-requisition")
    choose(s,["progress-kind",6])
    equal([s["bank"][1][4],s["bank"][2][4],s["bank"][3][4]],[3,1,0])
    equal([s["goods"][1][0],s["goods"][2][0],s["goods"][3][0]],[2,1,0])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:card-effects
func TestProgressPolitics(t *testing.T) {
	evaluate(t, progressFixture+`
def check():
    s = fixture()
    play(s,"right-of-way")
    equal(["progress-remove",6,7] in s["menu"],False)
    choose(s,["progress-remove",5,8])
    equal(s["stock"][2],14)
    play(s,"right-of-way")
    choose(s,["progress-remove",2,5])
    choose(s,["progress-build",0,2])
    equal([s["stock"][1],s["bank"][1][0]],[13,0])
    play(s,"mustering-call")
    equal([progress_ready(s,10),progress_ready(s,20),s["bank"][1][4]],[True,False,0])

    s = fixture()
    grant(s,2,"ward-clinic")
    grant(s,2,"ward-clinic")
    grant(s,2,"convoy-license")
    s["progress"]["decks"][1].remove(PROGRESS_TYPES[1].index("civic-charter"))
    s["progress"]["decks"][1].insert(0,PROGRESS_TYPES[1].index("civic-charter"))
    progress_draw(s,2,1)
    play(s,"quiet-inquiry")
    choose(s,["progress-seat",2])
    equal(s["menu"],[["progress-pass"],["progress-take-card","ward-clinic",2],["progress-take-card","convoy-license",1]])
    choose(s,["progress-take-card","convoy-license",1])
    equal([s["cards"],s["revealed"][2]],[[0,1,2,0],["civic-charter"]])

    s["progress"]["active"]["20"] = True
    play(s,"border-writ")
    choose(s,["progress-displace",5,20])
    equal([s["p"],s["menu"]],[2,[["progress-retreat",8]]])
    choose(s,["progress-retreat",8])
    equal([s["sites"][5],s["sites"][8],progress_ready(s,20)],[[0,0,[]],[2,0,[[20,2]]],True])

    s["score"],s["bank"][2] = [0,3,3,4],[1,3,0,0,0,0]
    play(s,"seizure-order")
    equal([s["p"],s["progressPhase"]],[2,"seizure"])
    choose(s,["progress-give",1])
    choose(s,["progress-give",0])
    equal([s["p"],s["progressPhase"]],[1,""])
    equal(s["bank"][2],[0,2,0,0,0,0])

    play(s,"pledge-levy")
    choose(s,["progress-seat",2])
    choose(s,["progress-knight",8,20])
    choose(s,["progress-replace",2,2])
    equal([s["sites"][2],s["sites"][8],progress_ready(s,31)],[[1,0,[[31,2]]],[0,0,[]],True])

    grant(s,1,"roving-levy")
    equal(["progress-play","roving-levy"] in call(s,"choices"),False)
    s["robberOnline"],s["robber"] = True,4
    s["goods"][2][2],s["bank"][3][5] = 1,1
    choose(s,["progress-play","roving-levy"])
    choose(s,["progress-robber",0])
    equal(s["progressRandom"],[3,1])
    choose(s,["progress-draw"],[2,0])
    equal([s["robber"],s["goods"][1][2],s["bank"][1][5]],[0,1,1])
    equal("progressRandom" in s,False)

    s["bank"][3][0] = 1
    play(s,"tribute-feast")
    equal([s["p"],s["menu"]],[3,[["progress-give",0]]])
    choose(s,["progress-give",0])
    equal([s["p"],s["bank"][1][0],s["bank"][3][0]],[1,1,0])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:card-effects
func TestProgressPoliticsBoundaries(t *testing.T) {
	evaluate(t, progressFixture+`
def check():
    s = fixture()
    s["roads"] = [[0,2,1],[2,5,2]]
    s["sites"][2] = [2,0,[[40,1]]]
    equal(["progress-remove",0,2] in progress_open_roads(s),True)
    s["roads"].append([2,9,1])
    equal(["progress-remove",0,2] in progress_open_roads(s),False)
    s["roads"].pop()
    s["sites"][2][0] = 1
    equal(["progress-remove",0,2] in progress_open_roads(s),False)

    s = fixture()
    s["roads"] = [[2,5,1]]
    s["progress"]["active"]["20"] = True
    play(s,"border-writ")
    choose(s,["progress-displace",5,20])
    equal([s["p"],s["menu"]],[2,[["progress-retreat",-1]]])
    choose(s,["progress-retreat",-1])
    equal([s["p"],s["sites"][5],progress_ready(s,20)],[1,[0,0,[]],False])

    s = fixture()
    s["sites"][3][2][0][1] = 2
    s["sites"][5][2][0][1] = 3
    s["progress"]["active"]["20"] = True
    equal(city_permit(s,["promote",3,10]),False)
    play(s,"pledge-levy")
    choose(s,["progress-seat",2])
    choose(s,["progress-knight",5,20])
    choose(s,["progress-replace",2,3])
    equal([s["sites"][2],s["sites"][5],s["levels"][1][1],progress_ready(s,31)],
          [[1,0,[[31,3]]],[0,0,[]],0,True])

    s["score"] = [0,3,4,4]
    s["bank"][2][0] = 1
    play(s,"seizure-order")
    equal([s["p"],s["progressPhase"],s["bank"][2][0]],[1,"",1])
    s["bank"][2][0] = 0
    play(s,"tribute-feast")
    equal([s["p"],s["progressPhase"],s["cards"][1]],[1,"",0])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:defence-progress
func TestProgressDefenceAndRobber(t *testing.T) {
	evaluate(t, progressFixture+`
def check():
    s = fixture()
    call(s,"seven")
    equal(s["progressPhase"],"")
    s["bank"][1][4] = 1
    equal(["activate",3,10] in city_offers(s),True)
    city_apply(s,["activate",3,10])
    equal([progress_ready(s,10),s["bank"][1][4]],[True,0])
    s["sites"][3][2][0][1] = 2
    s["progress"]["active"]["20"] = True
    for _ in range(7):
        call(s,"roll",[1,1,4])
    equal([s["barbarians"],s["robber"],s["p"],s["progressPhase"]],[0,4,1,"reward"])
    equal(s["progress"]["active"],{})
    choose(s,["progress-reward",1])
    equal([s["p"],s["progressPhase"],s["awards"]],[2,"reward",[1]])
    choose(s,["progress-reward",2])
    equal([s["p"],s["progressPhase"],s["awards"]],[1,"",[1,2]])
    equal(s["progress"]["defence"],[0,0,0,0])
    s["walls"][0] = 1
    s["sites"][6][1] = 3
    s["barbarians"] = 6
    call(s,"roll",[6,1,5])
    equal([s["p"],s["progressPhase"]],[1,"pillage"])
    choose(s,["progress-pillage",0])
    equal([s["p"],s["progressPhase"],s["walls"][0]],[2,"pillage",0])
    choose(s,["progress-pillage",4])
    equal([s["p"],s["sites"][6][1]],[1,3])
    # A chase can follow a card of the same turn. The robber is not that card.
    s["progressPlayed"] = "roving-levy"
    call(s,"seven")
    equal(s["progressPlayed"],"")
    choose(s,["progress-robber",0])
    equal([call(s,"block",0),call(s,"block",4)],[True,False])
    choose(s,["progress-steal",3])
    choose(s,["progress-draw"])
    equal([s["p"],s["progressPhase"]],[1,""])

    s = fixture()
    s["terrain"][4] = [4,7]
    s["barbarians"] = 6
    call(s,"roll",[2,2,6])
    equal([s["robberOnline"],s["robber"]],[True,-1])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:lost-cities
func TestLostCities(t *testing.T) {
	compareModel(t, "lost-cities", 48, progressFixture+`
def lose(classic, settlements, lost):
    s = fixture()
    if classic:
        s["classic"] = True
    s["sites"] = [[1,1,[]] for _ in range(settlements+lost)] + [[1,2,[[10,2]]],[2,1,[]],[2,1,[]]]
    s["walls"] = [0]*len(s["sites"])
    if lost:
        s["lostCities"] = list(range(settlements,settlements+lost))
    v = settlements+lost
    s["walls"][v] = 1
    progress_pending(s,"pillage",1,None)
    s["menu"] = [["progress-pillage",v]]
    choose(s,["progress-pillage",v])
    equal([s["sites"][v],s["walls"][v]],[[1,1,[[10,2]]],0])
    marked = s.get("lostCities",[])
    if not classic and not lost:
        equal("lostCities" in s,False)
    equal(marked[:lost],list(range(settlements,settlements+lost)))
    return "%s %d %d %d %d" % (str(classic).lower(),settlements,lost,settlements+lost+1-len(marked),len(marked))
def several():
    # Two seats lose cities on lower and higher corners. The list stays sorted,
    # and a city on its side is no target of the next attack.
    s = fixture()
    s["classic"] = True
    s["sites"] = [[1,2,[]],[2,2,[]],[1,1,[]],[1,1,[]],[1,1,[]],[1,1,[]],[1,1,[]],[1,2,[]],[2,1,[]],[2,1,[]],[2,1,[]],[2,1,[]],[2,1,[]],[3,1,[]]]
    s["walls"] = [0]*len(s["sites"])
    s["barbarians"] = 6
    call(s,"roll",[6,1,5])
    equal([s["p"],s["progressPhase"],s["menu"]],[1,"pillage",[["progress-pillage",0],["progress-pillage",7]]])
    choose(s,["progress-pillage",7])
    choose(s,["progress-pillage",1])
    equal(s["lostCities"],[1,7])
    s["barbarians"] = 6
    call(s,"roll",[6,1,5])
    equal([s["p"],s["menu"]],[1,[["progress-pillage",0]]])
    choose(s,["progress-pillage",0])
    equal([s["lostCities"],s["p"],s["progressPhase"]],[[0,1,7],1,""])
several()
rows = [lose(classic,n,lost) for classic in [False,True] for n in range(6) for lost in range(4)]
`)
}

// specscore:verifies feature/cities-and-knights#ac:knights-at-home
func TestKnightsAtHome(t *testing.T) {
	evaluate(t, progressFixture+`
def guarded():
    # Seat one has knight 10 inside the settlement at 3 and 31 outside at 8.
    s = fixture()
    s["sites"][3] = [1,1,[[10,2]]]
    s["sites"][8] = [1,0,[[31,1]]]
    s["bank"][1][4] = 2
    return s

def check():
    s = guarded()
    # Nobody pays grain for the knight at home.
    equal([m for m in city_offers(s) if m[0] == "activate"],[["activate",8,31]])
    equal([city_permit(s,["activate",3,10]),city_permit(s,["activate",8,31])],[False,True])
    play(s,"mustering-call")
    equal(s["progress"]["active"],{"31":True})
    equal([knight_ready(s,3,10),knight_ready(s,8,31)],[True,True])

    # The attack ends the paid readiness only. Both ranks count before it.
    for seat in [2,3]:
        for site in s["sites"]:
            if site[0] == seat:
                site[2] = []
    s["sites"][0][1],s["sites"][1],s["sites"][4],s["sites"][6] = 2,[1,3,[]],[2,2,[]],[3,1,[]]
    s["barbarians"] = 6
    progress_attack(s)
    equal([s["progress"]["defence"],s["progress"]["active"]],[[0,1,0,0],{}])
    equal([knight_ready(s,3,10),knight_ready(s,8,31)],[True,False])

    # A paid knight gives up its readiness at the door and leaves inactive.
    s = guarded()
    s["progress"]["active"] = {"31":True}
    s["sites"][8],s["sites"][3] = [0,0,[]],[1,2,[[10,2],[31,1]]]
    call(s,"applied",["move",8,3,31])
    equal([s["progress"]["active"],knight_ready(s,3,31)],[{},True])
    s["sites"][3][2],s["sites"][8] = [[10,2]],[1,0,[[31,1]]]
    call(s,"applied",["move",3,8,31])
    equal(knight_ready(s,8,31),False)

    # Two knights stay when the barbarians turn their city into a settlement.
    s = guarded()
    s["sites"][3] = [1,2,[[10,2],[31,1]]]
    s["sites"][8] = [0,0,[]]
    progress_pending(s,"pillage",1,None)
    s["menu"] = [["progress-pillage",3]]
    choose(s,["progress-pillage",3])
    equal(s["sites"][3],[1,1,[[10,2],[31,1]]])

    # A card that takes a knight out of a home takes it out inactive.
    s = guarded()
    s["sites"][5] = [2,1,[[20,2]]]
    play(s,"pledge-levy")
    choose(s,["progress-seat",2])
    choose(s,["progress-knight",5,20])
    choose(s,["progress-replace",2,2])
    equal([s["sites"][5],s["sites"][2][0],s["progress"]["active"]],[[2,1,[]],1,{}])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:progress-decks
// specscore:verifies feature/cities-and-knights#ac:card-effects
func TestProgressRefusals(t *testing.T) {
	th := &starlark.Thread{Name: "progress refusal"}
	pack, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "packs/cities-and-knights/develop.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	cases := map[string]string{
		`call(fixture(),"init",[list(range(18)),[0]*18,list(range(18))])`:                 "invalid progress deck permutation",
		`call(fixture(),"init",[list(range(17))+[True],list(range(18)),list(range(18))])`: "invalid progress deck permutation",
		`call(fixture(),"roll",[1,0,4])`:                                                  "invalid progress dice",
		`choose(fixture(),["progress-play","ward-clinic"])`:                               "progress card unavailable",
		`play(fixture(),"public-archive")`:                                                "progress card unavailable",
		`play(fixture(),"dialwright")`:                                                    "progress card unavailable",
		`s = fixture(); call(s,"begin"); play(s,"hoistwright")`:                           "progress card unavailable",
		`s = fixture(); s["die"] = 0; play(s,"hoistwright")`:                              "progress card unavailable",
		`s = fixture(); play(s,"contour-survey"); choose(s,["progress-number",3])`:        "stale or invalid progress decision",
		`s = fixture(); play(s,"market-steward"); choose(s,["progress-merchant",4])`:      "stale or invalid progress decision",
		`s = fixture(); s["robberOnline"] = True; s["bank"][2][0] = 1; play(s,"roving-levy"); choose(s,["progress-robber",0]); choose(s,["progress-draw"],[1])`: "invalid progress entropy",
		`s = fixture(); s["robberOnline"] = True; s["bank"][2][0] = 1; play(s,"roving-levy"); choose(s,["progress-robber",0]); choose(s,["progress-draw"])`:     "invalid progress entropy",
	}
	for code, expected := range cases {
		t.Run(expected+code, func(t *testing.T) {
			source := progressFixture + "\ndef check():\n    " + code + "\ncheck()\n"
			_, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "refusal.star", source, pack)
			if err == nil || !strings.Contains(err.Error(), expected) {
				t.Fatalf("expected %q, got %v", expected, err)
			}
		})
	}
}

// specscore:verifies feature/cities-and-knights#ac:defence-progress
func TestProgressUnitsPreserveOwnerAndOrder(t *testing.T) {
	evaluate(t, progressFixture+`
s = {"sites":[[0,0,[]],[2,0,[[7,2]]],[1,0,[[9,2],[3,1]]],[1,1,[]],[1,0,[[5,3]]]]}
equal(progress_units(s,1), [(2,9,2),(2,3,1),(4,5,3)])
equal(progress_units(s,2), [(1,7,2)])
equal(progress_units(s,3), [])
`)
}
