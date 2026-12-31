package city

import (
	"bytes"
	"os"
	"os/exec"
	"strings"
	"testing"

	starjson "go.starlark.net/lib/json"
	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

func evaluate(t *testing.T, tests string) starlark.StringDict {
	t.Helper()
	th := &starlark.Thread{Name: "city"}
	th.SetMaxExecutionSteps(100_000_000)
	pack, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "packs/cities-and-knights/develop.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	pack["json"] = starjson.Module
	out, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "tests.star", tests, pack)
	if err != nil {
		t.Fatal(err)
	}
	return out
}

func compareModel(t *testing.T, mode string, count int, test string) {
	t.Helper()
	raw, err := exec.Command("lean", "-DwarningAsError=true", "--run", "packs/cities-and-knights/Develop.lean", mode).CombinedOutput()
	if err != nil {
		t.Fatalf("%v\n%s", err, raw)
	}
	lines := strings.Split(strings.TrimSpace(string(raw)), "\n")
	rows := evaluate(t, test)["rows"].(*starlark.List)
	if len(lines) != count+3 || rows.Len() != count {
		t.Fatalf("expected %d %s rows, Lean %d with headers and Starlark %d", count, mode, len(lines), rows.Len())
	}
	for i, want := range lines[3:] {
		got, _ := starlark.AsString(rows.Index(i))
		if want != got {
			t.Fatalf("%s model mismatch on %d: Lean %q, Starlark %q", mode, i, want, got)
		}
	}
}

// specscore:verifies feature/cities-and-knights#ac:guilds
func TestCityTerrain(t *testing.T) {
	compareModel(t, "terrain", 28, `
def compare():
    rows = []
    for r in range(-1,6):
        for base in range(4):
            s = {"bank":[[], [0]*6, [0]*6], "sites":[[1,base,[]]],
                 "tiles":[[0]], "terrain":[[r,0 if r == -1 else 9]]}
            city_setup(s)
            city_produce(s,0)
            delta = s["bank"][1] + s["goods"][1]
            rows.append(" ".join([str(x) for x in [r,base,s["guilds"][0],delta]]))
    return rows
rows = compare()
`)
}

// specscore:verifies feature/cities-and-knights#ac:guilds
func TestCityTerrainExamples(t *testing.T) {
	evaluate(t, `
def check():
    # Commodity or a second resource for every producing corner, even off turn.
    for n in [2,3,4]:
        s = {"p":1, "tiles":[[0,1,2,3,4,5]]*7,
             "sites":[[1,1,[]],[1,2,[]],[n,2,[]],[n,3,[]],[1,0,[[9,3]]],[0,0,[]]],
             "terrain":[[5,8],[4,2],[0,5],[2,4],[1,6],[3,7],[-1,0]],
             "bank":[[]]+[[7]*6 for _ in range(n)]}
        city_setup(s)
        if s["guilds"] != [2,-1,0,-1,1,-1,-1]:
            fail("guilds must follow actual resource IDs")
        if s["goods"] != [[]]+[[0]*3]*n or s["bank"] != [[]]+[[7]*6]*n:
            fail("setup must not pay income")
        # A direct call must also be harmless. Index -1 would otherwise credit wool.
        city_produce(s,6)
        if s["goods"] != [[]]+[[0]*3]*n or s["bank"] != [[]]+[[7]*6]*n:
            fail("desert must not change any hand")
        for i in range(6):
            city_produce(s,i)
        if s["goods"] != [[],[1,1,1]]+[[0]*3]*(n-2)+[[2,2,2]]:
            fail("paper, coin and cloth once per city or metropolis")
        if s["bank"] != [[],[7,7,8,8,8,7]]+[[7]*6]*(n-2)+[[7,7,9,9,9,7]]:
            fail("brick, iron and grain once per city or metropolis")

    # Older games with terrain and test fixtures without it keep position-based guilds.
    for width in [4,6]:
        s = {"tiles":[[0],[0]], "sites":[[1,2,[]]], "bank":[[],[0]*width,[0]*width]}
        if width == 4:
            s["terrain"] = [[2,6],[3,8]]
        city_setup(s)
        city_produce(s,0)
        city_produce(s,1)
        if s["guilds"] != [0,2] or s["goods"][1] != [1,0,1] or s["bank"][1] != [0]*width:
            fail("legacy production")
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:guilds
// specscore:verifies feature/cities-and-knights#ac:improvements
func TestCityModel(t *testing.T) {
	compareModel(t, "city", 2056, `
def record(fields):
    return " ".join([str(x).lower() for x in fields])

def compare():
    result=[]
    s={"p":1, "tiles":[[0]]*19, "sites":[[1,0,[]]], "bank":[[],[0,0],[0,0]]}
    city_setup(s)
    for i in range(19):
        for base in range(4):
            s["sites"][0][1]=base
            s["goods"][1]=[0,0,0]
            city_produce(s,i)
            guild=s["guilds"][i]
            if any([n for k,n in enumerate(s["goods"][1]) if k != guild]):
                fail("wrong commodity")
            result.append(record(["guild",i,base,guild,s["goods"][1][guild]]))
    for a in range(6):
        for b in range(6):
            for c in range(6):
                s["levels"][1]=[a,b,c]
                result.append(record(["unlock",a,b,c,city_permit(s,["metropolis",0])]))
    for j in range(3):
        for city in [False,True]:
            s["sites"]=[[1,2 if city else 1,[]],[2,3,[]]]
            for level in range(6):
                for target in range(7):
                    for goods in range(7):
                        s["bank"][1]=[0,0]
                        s["levels"][1]=[0,0,0]
                        s["goods"][1]=[0,0,0]
                        s["levels"][1][j]=level
                        s["goods"][1][j]=goods
                        m=["improve",j,target]
                        ok=city_permit(s,m)
                        if ok:
                            city_apply(s,m)
                        result.append(record(["improve",j,city,level,target,goods,ok,
                            s["levels"][1][j],s["goods"][1][j]]+s["bank"][1]))
    return result

rows=compare()
`)
}

// specscore:verifies feature/cities-and-knights#ac:improvements
func TestCityBoard(t *testing.T) {
	evaluate(t, `
def check(ok, msg):
    if not ok:
        fail(msg)

def trial(n):
    s={"p":n, "tiles":[[0,1,2,3,4,5]]*19,
       "sites":[[1,1,[]],[1,2,[]],[n,2,[]],[n,3,[]],[n,0,[[9,3]]],[0,0,[]]],
       "bank":[[]]+[[4,5,1,2] for _ in range(n)]}
    city_setup(s)
    check(s["cityRules"]=={"price":[1,2,3,4,5],"reward":[[1,1],[0,2],[3,0]],"unlock":2},"policy")
    check(s["goods"]==s["levels"] and s["levels"]==[[]]+[[0]*3 for _ in range(n)],"fresh seats")
    check(city_offers(s)==[["improve",j,1] for j in range(3)],"opening offers")
    check(city_permit(s,["farm",4]) and city_permit(s,["recruit",0]),"unrelated action")
    for bad in [[], ["improve"], ["improve",0], ["improve",True,1], ["improve",1,True],
                ["improve",3,1], ["improve",-1,1], ["improve",0,1,2]]:
        check(not city_permit(s,bad),"malformed offer")
    city_produce(s,0)
    city_produce(s,1)
    city_produce(s,3)
    check(s["goods"][1]==[1,1,1] and s["goods"][n]==[2,2,2],"per-city income")
    first=["improve",2,1]
    check(city_permit(s,first),"funded")
    city_apply(s,first)
    check(s["bank"][n]==[7,5,1,2] and s["goods"][n]==[2,2,1],"trade")
    check(s["levels"][n]==[0,0,1] and not city_permit(s,first),"one step only")
    check(not city_permit(s,["metropolis",2]),"still locked")
    second=["improve",2,2]
    check(not city_permit(s,second),"cloth short despite other goods")
    city_produce(s,7)
    s["sites"][2]=[1,2,[]]
    s["sites"][3]=[n,1,[]]
    check(not city_permit(s,second),"lost last city")
    check(s["goods"][n]==[2,2,3] and s["levels"][n]==[0,0,1],"no reset")
    s["sites"][3]=[n,3,[]]
    city_apply(s,second)
    check(city_permit(s,["metropolis",2]),"unlock")
    check(s["goods"][n]==[2,2,1] and s["bank"][n]==[10,5,1,2],"second reward")
    for p in range(1,n):
        check(s["levels"][p]==[0]*3 and s["bank"][p]==[4,5,1,2],"other seat untouched")
        check(s["goods"][p]==([1,1,2] if p==1 else [0]*3),"other goods")
    s["levels"][n]=[5,3,5]
    check(city_offers(s)==[["improve",1,4]],"cap")
    s["levels"][n]=[5,5,5]
    check(city_offers(s)==[],"all capped")

def board():
    for n in [2,3,4]:
        trial(n)
board()
`)
}

// specscore:verifies feature/cities-and-knights#ac:walls
func TestWalls(t *testing.T) {
	compareModel(t, "walls", 128, `
def example(own,base,count,bricks):
    p = 2
    s = {"p":p, "cost":{}, "tiles":[], "bank":[[],[5]*6,[4,3,bricks,1,1,1]],
         "sites":[[p if own else 1,base,[]]]+[[p,2,[]]]*count+[[1,2,[]]]}
    city_setup(s)
    if any(s["walls"]) or s["cost"]["wall"] != [0,0,2,0,0,0]:
        fail("wall setup")
    s["walls"] = [0]+[p]*count+[1]
    move = ["wall",0]
    ok = city_permit(s,move)
    if ok != (move in city_offers(s)):
        fail("permission disagreement")
    for bad in [["wall"],["wall",True],["wall",-1],["wall",0,1],["wall",count+2]]:
        if city_permit(s,bad):
            fail("malformed wall")
    if ok:
        city_apply(s,move)
        if s["walls"][0] != p or city_permit(s,move) or move in city_offers(s):
            fail("wall missing or repeated")
    if s["bank"] != [[],[5]*6,[4,3,bricks-(2 if ok else 0),1,1,1]]:
        fail("unexpected debit")
    limit = city_limit(s,p)
    s["walls"][0] = p
    city_reconcile(s)
    if city_limit(s,1) != 9 or s["walls"][1:] != [p]*count+[1]:
        fail("other walls changed")
    kept = s["walls"][0] == p
    if city_limit(s,p) != 7 + 2*(count+int(kept)):
        fail("stale protection")
    return " ".join([str(x).lower() for x in [own,base,count,bricks,ok,s["bank"][p][2],limit,kept]])

rows = [example(own,b,n,k) for own in [False,True] for b in range(4) for n in range(4) for k in range(4)]
`)
}

// specscore:verifies feature/cities-and-knights#ac:walls
func TestWallRefusals(t *testing.T) {
	pack, err := starlark.ExecFileOptions(&syntax.FileOptions{}, &starlark.Thread{}, "packs/cities-and-knights/develop.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, invalid := range []string{"s['bank'][1][2]=1", "s['walls'][0]=1", "s['walls']=[0,1,1,1]"} {
		source := `s={"p":1, "tiles":[], "bank":[[],[3]*6], "sites":[[1,2,[]]]*4}
city_setup(s)
` + invalid + `
city_apply(s,["wall",0])`
		_, err := starlark.ExecFileOptions(&syntax.FileOptions{}, &starlark.Thread{}, "invalid.star", source, pack)
		if err == nil || !strings.Contains(err.Error(), "invalid wall") {
			t.Fatalf("expected rejection for %s, got %v", invalid, err)
		}
	}
}

// specscore:verifies feature/cities-and-knights#ac:guilds
// specscore:verifies feature/cities-and-knights#ac:walls
// specscore:verifies feature/cities-and-knights#ac:events
func TestCityProofs(t *testing.T) {
	source, err := os.ReadFile("packs/cities-and-knights/Develop.lean")
	if err != nil {
		t.Fatal(err)
	}
	proof := exec.Command("lean", "-DwarningAsError=true", "--stdin")
	proof.Stdin = bytes.NewReader(append(source, "\n#print axioms exactlyOneBonus\n#print axioms desertPaysNothing\n#print axioms awardRequiresEmpty\n#print axioms quietFace\n#print axioms exactThreshold\n#print axioms protectedHand\n#print axioms Progress.lossKeepsPieces\n#print axioms Progress.earlierLoss\n"...))
	proofOutput, err := proof.CombinedOutput()
	const expected = "'exactlyOneBonus' depends on axioms: [propext]\n" +
		"'desertPaysNothing' depends on axioms: [propext]\n" +
		"'awardRequiresEmpty' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'quietFace' depends on axioms: [propext, Quot.sound]\n" +
		"'exactThreshold' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'protectedHand' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'Progress.lossKeepsPieces' depends on axioms: [propext, Quot.sound]\n" +
		"'Progress.earlierLoss' depends on axioms: [propext]\n"
	if err != nil || !strings.HasSuffix(string(proofOutput), expected) {
		t.Fatalf("unexpected proof audit: %v\n%s", err, proofOutput)
	}
}

// specscore:verifies feature/cities-and-knights#ac:events
func TestCityEvents(t *testing.T) {
	raw, err := exec.Command("lean", "-DwarningAsError=true", "--run", "packs/cities-and-knights/Develop.lean", "events").CombinedOutput()
	if err != nil {
		t.Fatalf("%v\n%s", err, raw)
	}
	lines := strings.Split(strings.TrimSpace(string(raw)), "\n")
	rows := evaluate(t, `
def compare_events():
    result=[]
    for red in range(1,7):
        for event in range(1,7):
            for track in range(3):
                for level in range(6):
                    for score in [0,1]:
                        for held in [0,1]:
                            levels = [0,0,0]
                            levels[track] = level
                            s = {"p":3, "score":[0,1,1,score,1], "cards":[0,0,0,held,0],
                                 "levels":[[],[5,5,5],[0,0,0],levels,[5,5,5]], "awards":[2]}
                            city_event(s,red,event)
                            fields=[red,event,track,level,score,held,s["awards"],s["cards"]]
                            result.append(" ".join([str(x) for x in fields]))
    return result
rows=compare_events()
`)["rows"].(*starlark.List)
	if len(lines) != 2595 || rows.Len() != 2592 {
		t.Fatalf("unexpected event row counts, Lean %d with headers and Starlark %d", len(lines), rows.Len())
	}
	for i, want := range lines[3:] {
		got, _ := starlark.AsString(rows.Index(i))
		if want != got {
			t.Fatalf("event model mismatch on %d: Lean %q, Starlark %q", i, want, got)
		}
	}
}

// specscore:verifies feature/cities-and-knights#ac:events
func TestCityEventExamples(t *testing.T) {
	evaluate(t, `
def check_events():
    for n in [2,3,4]:
        for active in range(1,n+1):
            s = {"p":active, "score":[0]+[1]*n, "cards":[0]*(n+1), "levels":[[]]+[[1,2,5]]*n,
                 "sites":[[1,1,[]]], "goods":[[]]+[[4,2,1]]*n}
            city_event(s,3,1)
            if s["awards"] != []:
                fail("science over threshold")
            city_event(s,3,2)
            if s["awards"] != list(range(active,n+1))+list(range(1,active)):
                fail("politics order")
            city_event(s,6,3)
            if s["awards"] != [] or s["cards"] != [0]+[1]*n:
                fail("full slots")
            s["cards"][active]=0
            city_event(s,6,3)
            if s != {"p":active, "score":[0]+[1]*n, "cards":[0]+[1]*n, "levels":[[]]+[[1,2,5]]*n,
                     "sites":[[1,1,[]]], "goods":[[]]+[[4,2,1]]*n, "awards":[active]}:
                fail("trade eligible without city or unrelated mutation")
            city_event(s,2,4)
            if s["awards"] != []:
                fail("stale awards")
check_events()
`)
	pack, err := starlark.ExecFileOptions(&syntax.FileOptions{}, &starlark.Thread{}, "packs/cities-and-knights/develop.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, bad := range []starlark.Value{starlark.MakeInt(0), starlark.MakeInt(7), starlark.True, starlark.String("2")} {
		for _, faces := range []starlark.Tuple{{bad, starlark.MakeInt(1)}, {starlark.MakeInt(1), bad}} {
			s := starlark.NewDict(0)
			_, err := starlark.Call(&starlark.Thread{}, pack["city_event"], append(starlark.Tuple{s}, faces...), nil)
			if err == nil || !strings.Contains(err.Error(), "invalid city die") || s.Len() != 0 {
				t.Fatalf("dice %s: %v state %s", faces, err, s)
			}
		}
	}
}
