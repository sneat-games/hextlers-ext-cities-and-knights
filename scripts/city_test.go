package city

import (
	"bytes"
	"os"
	"os/exec"
	"strings"
	"testing"

	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

func evaluate(t *testing.T, tests string) starlark.StringDict {
	t.Helper()
	th := &starlark.Thread{Name: "city"}
	th.SetMaxExecutionSteps(2_000_000)
	pack, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "packs/cities-and-knights/develop.star", nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	out, err := starlark.ExecFileOptions(&syntax.FileOptions{}, th, "tests.star", tests, pack)
	if err != nil {
		t.Fatal(err)
	}
	return out
}

// specscore:verifies feature/cities-and-knights#ac:guilds
// specscore:verifies feature/cities-and-knights#ac:improvements
func TestCityModel(t *testing.T) {
	raw, err := exec.Command("lean", "-DwarningAsError=true", "--run", "packs/cities-and-knights/Develop.lean", "city").CombinedOutput()
	if err != nil {
		t.Fatalf("%v\n%s", err, raw)
	}
	lines := strings.Split(strings.TrimSpace(string(raw)), "\n")
	if len(lines) != 2059 {
		t.Fatalf("expected 3 headers and 2056 model rows, got %d", len(lines))
	}
	rows := evaluate(t, `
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
`)["rows"].(*starlark.List)
	if rows.Len() != 2056 {
		t.Fatal(rows.Len())
	}
	for i, want := range lines[3:] {
		got, _ := starlark.AsString(rows.Index(i))
		if want != got {
			t.Fatalf("city model mismatch on %d: Lean %q, Starlark %q", i, want, got)
		}
	}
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

// specscore:verifies feature/cities-and-knights#ac:events
func TestCityEvents(t *testing.T) {
	source, err := os.ReadFile("packs/cities-and-knights/Develop.lean")
	if err != nil {
		t.Fatal(err)
	}
	proof := exec.Command("lean", "-DwarningAsError=true", "--stdin")
	proof.Stdin = bytes.NewReader(append(source, "\n#print axioms awardRequiresEmpty\n#print axioms quietFace\n#print axioms exactThreshold\n"...))
	proofOutput, err := proof.CombinedOutput()
	const expected = "'awardRequiresEmpty' depends on axioms: [propext, Classical.choice, Quot.sound]\n" +
		"'quietFace' depends on axioms: [propext, Quot.sound]\n" +
		"'exactThreshold' depends on axioms: [propext, Classical.choice, Quot.sound]\n"
	if err != nil || !strings.HasSuffix(string(proofOutput), expected) {
		t.Fatalf("unexpected proof audit: %v\n%s", err, proofOutput)
	}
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
