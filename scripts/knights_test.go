package city

import "testing"

// specscore:verifies feature/cities-and-knights#ac:defence-progress
func TestWhoLosesACity(t *testing.T) {
	compareModel(t, "attacks", 27*8*3, progressFixture+`
def compare():
    rows = []
    flags = [False,True]
    for powers in [[a,b,c] for a in range(3) for b in range(3) for c in range(3)]:
        for cities in [[a,b,c] for a in flags for b in flags for c in flags]:
            for threat in [3,5,6]:
                s = {"p":1,"score":[0,3,3,3],"sites":[],"terrain":[[-1,0]],"barbarians":6,"robberOnline":False,
                     "progress":{"active":{"1":True,"2":True,"3":True},"queue":[],"decks":[[0]],"defence":[0]*4}}
                for seat in [1,2,3]:
                    if powers[seat-1]:
                        s["sites"].append([seat,0,[[seat,powers[seat-1]]]])
                    # A knight that is not ready never helps.
                    s["sites"].append([seat,0,[[seat+10,3]]])
                    if cities[seat-1]:
                        s["sites"].append([seat,2,[]])
                # Metropolises count for the attack and are safe.
                for i in range(threat-len([c for c in cities if c])):
                    s["sites"].append([1+i%3,3,[]])
                progress_attack(s)
                equal([s["barbarians"],s["progress"]["active"]],[0,{}])
                rows.append(str([seat for phase,seat,_ in s["progress"]["queue"] if phase == "pillage"]))
    return rows
rows = compare()
`)
}

// specscore:verifies feature/cities-and-knights#ac:displaced-knights
func TestDisplacedKnightRetreats(t *testing.T) {
	compareModel(t, "retreats", 4*81, progressFixture+`
NETS = [[[0,1],[1,2],[2,3],[1,4]],[[0,1],[1,2],[2,3],[0,3],[3,4]],[[0,1],[2,3],[3,4]],[]]
def displaced(stands,net=0,homes=0):
    # Homes and knights take turns on the corners. Rival roads never help.
    s = fixture()
    s["sites"] = [[1,0,[[10,2]]]]
    for v,stand in enumerate(stands):
        home = (v+homes)%2 == 0
        s["sites"].append([[0,0,[]],[2,1,[]] if home else [2,0,[[40+v,1]]],[3,2,[]] if home else [1,0,[[50+v,1]]]][stand])
    s["roads"] = [[a,b,2] for a,b in NETS[net]]+[[0,2,1],[0,4,3]]
    return s

def compare():
    rows = []
    for net in range(4):
        for stands in [[a,b,c,d] for a in range(3) for b in range(3) for c in range(3) for d in range(3)]:
            s = displaced(stands,net)
            call(s,"displaced",[2,0,[20,1]])
            equal([s["p"],s["progressPhase"],s["progress"]["owner"]],[2,"retreat",1])
            rows.append(str([v for _,v in s["menu"]]))
            other = displaced(stands,net,1)
            equal(progress_retreats(other,2,0),s["menu"])
    return rows

def check():
    # The knight keeps its rank and its state. The turn returns to seat one.
    for ready in [False,True]:
        for played in ["","border-writ","roving-levy"]:
            s = displaced([1,0,0,0])
            s["progress"]["active"] = {"20":True} if ready else {}
            s["progressPlayed"] = played
            call(s,"displaced",[2,0,[20,2]])
            equal([s["progressPlayed"],s["progress"]["pending"]],["",[0,[20,2]]])
            choose(s,["progress-retreat",3])
            equal([s["sites"][3],progress_ready(s,20)],[[2,0,[[20,2]]],ready])
            equal([s["p"],s["progressPhase"],s["progress"]["pending"],s["menu"]],[1,"",None,[]])
    # Without a corner it returns to the supply and can be recruited again.
    s = displaced([2,0,0,0])
    s["sites"].append([2,0,[[21,1]]])
    s["progress"]["active"] = {"20":True}
    call(s,"displaced",[2,0,[20,1]])
    equal(s["menu"],[["progress-retreat",-1]])
    choose(s,["progress-retreat",-1])
    equal([s["progress"]["active"],progress_units(s,2),s["p"]],[{},[(5,21,1)],1])
    s["p"] = 2
    equal(city_permit(s,["recruit",2]),True)
rows = compare()
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:displaced-knights
func TestKnightPiecesAndRanks(t *testing.T) {
	evaluate(t, progressFixture+`
def army(ranks,politics=0):
    s = fixture()
    s["sites"] = [[1,0,[[i+1,rank]]] for i,rank in enumerate(ranks)] + [[1,1,[]],[0,0,[]]]
    s["levels"][1][1] = politics
    return s

def check():
    # Two pieces of each rank. A promotion returns the old piece.
    for ranks,recruit in [([],True),([1],True),([1,1],False),([1,1,2,2,3,3],False),([1,2,2,3,3],True)]:
        equal(city_permit(army(ranks),["recruit",len(ranks)+1]),recruit)
    for ranks,politics,want in [([1,2],0,True),([1,2,2],5,False),([2],2,False),([2],3,True),([2,3,3],5,False),([3],5,False)]:
        equal(city_permit(army(ranks,politics),["promote",0,1]),want)
    s = army([1,1])
    s["progress"]["active"] = {"1":True}
    s["sites"][0][2][0][1] = 2
    call(s,"applied",["promote",0,1])
    equal([progress_ready(s,1),city_permit(s,["recruit",3]),city_permit(s,["promote",0,1])],[True,True,False])
    # Another knight can still be promoted, and this one after the turn.
    equal(city_permit(s,["promote",1,2]),True)
    s["levels"][1][1] = 3
    equal(city_permit(s,["promote",0,1]),False)
    call(s,"end")
    equal(city_permit(s,["promote",0,1]),True)
    # A knight recruited in this turn can be readied for one grain.
    s = army([1])
    s["bank"][1][4] = 1
    equal(["activate",0,1] in city_offers(s),True)
    city_apply(s,["activate",0,1])
    equal([progress_ready(s,1),s["bank"][1][4],city_permit(s,["activate",0,1])],[True,0,False])

    # The robber waits for the first attack, and it takes seven steps.
    s = fixture()
    for step in range(1,7):
        call(s,"roll",[1,1,4+step%3])
        call(s,"seven")
        equal([s["barbarians"],s["progressPhase"],s["robber"],s["robberOnline"]],[step,"",-1,False])
check()
`)
}

// specscore:verifies feature/cities-and-knights#ac:defence-progress
func TestShipThreatAndActivation(t *testing.T) {
	compareModel(t, "knights", 7*2*6+64*3+2*4*3*2+4, progressFixture+`
def row(items):
    return " ".join([str(item).lower() for item in items])

def sea(sites,active):
    return {"p":1,"score":[0,3,3,3],"sites":sites,"terrain":[[0,5],[-1,0]],"barbarians":6,"robberOnline":False,"robber":-1,
            "progress":{"active":active,"queue":[],"decks":[[0]],"defence":[0]*4}}

def compare():
    rows = []
    for steps in range(7):
        for online in [False,True]:
            for face in range(1,7):
                s = fixture()
                s["barbarians"],s["robberOnline"],s["robber"] = steps,online,0 if online else -1
                s["progress"]["active"] = {"10":True}
                call(s,"roll",[1,1,face])
                attack = s["progress"]["active"] == {}
                # The first attack puts the robber on the desert, a later one leaves it.
                equal(s["robber"],0 if online else 4 if attack else -1)
                rows.append(row(["ship",steps,online,face,s["barbarians"],attack,s["robberOnline"]]))
    for bases in [[a,b,c] for a in range(4) for b in range(4) for c in range(4)]:
        for power in range(1,4):
            s = sea([[1,0,[[1,power]]]]+[[2+i%2,base,[]] for i,base in enumerate(bases)],{"1":True})
            progress_attack(s)
            rows.append(row(["threat"]+bases+[power,s["progress"]["defence"][1] == 1]))
    for own in [False,True]:
        for home in range(4):
            for grain in range(3):
                for activated in [False,True]:
                    s = {"p":1,"sites":[[1 if own else 2,home,[[10,1]]]],"bank":[[],[0]*6,[0]*6],"walls":[0],
                         "levels":[[],[5,5,5],[5,5,5]],"cityRules":CITY_RULES,
                         "progress":{"active":{"10":True} if activated else {}}}
                    s["bank"][1][4] = grain
                    m,left = ["activate",0,10],"none"
                    allowed = city_permit(s,m)
                    equal(m in city_offers(s),allowed)
                    if allowed:
                        city_apply(s,m)
                        equal(s["progress"]["active"],{"10":True})
                        left = s["bank"][1][4]
                    rows.append(row(["activate",own,home,grain,activated,left]))
    for basics in range(4):
        s = {"p":1,"sites":[[1,0,[[i+1,1]]] for i in range(basics)]+[[1,0,[[9,2]]],[0,0,[]]],"progress":{}}
        rows.append(row(["recruit",basics,city_permit(s,["recruit",basics+1])]))
    return rows
rows = compare()
`)
}

// specscore:verifies feature/cities-and-knights#ac:defence-progress
func TestClassicDefence(t *testing.T) {
	compareModel(t, "defence", 27*4*3, progressFixture+`
def attacked(powers,threat,given,classic=True,p=1):
    # The points went to seat three. Eliminated seat four never counts.
    s = {"p":p,"score":[0,3,3,3,0],"terrain":[[-1,0]],"barbarians":6,"robberOnline":False,
         "sites":[[i+1,0,[[i+1,power]]] for i,power in enumerate(powers) if power]+[[1,3,[]]]*threat,
         "progress":{"active":{"1":True,"2":True,"3":True},"queue":[],"decks":[[0]],"defence":[0,0,0,given,0]}}
    if classic:
        s["classic"] = True
    progress_attack(s)
    return s

def compare():
    rows = []
    for powers in [[a,b,c] for a in range(3) for b in range(3) for c in range(3)]:
        for threat in range(4):
            for given in [0,5,6]:
                s = attacked(powers,threat,given)
                points = s["progress"]["defence"]
                points[3] -= given
                draws = [seat for phase,seat,_ in s["progress"]["queue"] if phase == "reward"]
                rows.append("%d %s" % (points.index(1) if 1 in points else 0,draws))
    return rows

def check():
    # The player on turn draws first. Earlier games keep their rules.
    equal([seat for _,seat,_ in attacked([0,0,0],0,0,p=2)["progress"]["queue"]],[2,3,1])
    equal(attacked([0,0,0],0,0,classic=False)["progress"]["queue"],[])
    equal(attacked([2,1,0],0,6,classic=False)["progress"]["defence"],[0,1,0,6,0])
rows = compare()
check()
`)
}
