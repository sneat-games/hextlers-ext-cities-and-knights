"""Run placed-game traces and scoped authorship checks with exact provider sources."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile

from check import ROOT, require, run
from trace_states import verify_authority_states


def digest(path):
    if path.is_file():
        return hashlib.sha256(path.read_bytes()).hexdigest()
    files = sorted(p for p in path.rglob("*") if p.is_file() and ".git" not in p.parts
                   and p.suffix in {".go", ".mod", ".sum", ".star", ".lean", ".json"})
    value = hashlib.sha256()
    for file in files:
        value.update(str(file.relative_to(path)).encode() + b"\0")
        value.update(hashlib.sha256(file.read_bytes()).digest())
    return value.hexdigest()


def refusal_cases(path):
    for refused in json.loads(path.read_bytes()):
        state = refused["before"]
        actor = state["progress"]["owner"]
        seat = state["p"]
        yield {"name": refused["name"], "card": refused["card"], "phase": refused["phase"],
               "actor": actor, "responder": seat if seat != actor else 0, "targets": [],
               "command": {"actor": actor, "seat": seat, "move": refused["step"][0], "targets": []},
               "step": refused["step"], "before": state, "want": {"refused": refused["reason"]}}


def compare_model(pack, fixture_path, receipt, work):
    trace = json.loads(fixture_path.with_suffix(".json.traces").read_bytes())
    refused = list(refusal_cases(fixture_path.with_suffix(".json.refusals")))
    path = work / "model-inputs.json"
    # The model derives its own decisions from typed facts and committed state.
    # It never receives the interpreter output it is being compared to.
    path.write_text(json.dumps([{k: v for k, v in x.items() if k not in ("want", "after")}
                                for x in trace + refused]))
    raw = run("lean", "-DwarningAsError=true", "--run", pack / "Develop.lean", "progress-traces", path)
    modeled = json.loads(raw.splitlines()[-1])
    results = dict(modeled["cases"])
    for case in trace + refused:
        require(results.get(case["name"]) == case["want"], f"Independent Lean mismatch at {case['name']}")
    verify_authority_states(trace, results, json.loads((pack / "manifest.json").read_bytes()))

    cards = receipt["cards"]
    events = {x["card"]: results[x["name"]]["event"] for x in trace if x["phase"] in ("play", "draw")}
    require(len(events) == 25 and all(events[row[0].removesuffix("-empty")][2] == row[2] for row in cards),
            "Modeled events and trace metrics differ")
    city = next(row for row in cards if row[0] == "ward-clinic")
    require(city[-1] == modeled["clinic"] == [0,2,0,1,1,0], "Missing Iron World's exact discounted debit")
    require(receipt["defence"][2] == modeled["defence"] and receipt["defence"][3] == ["reward","reward"],
            "Three-seat defence did not match tied reward expectations")
    return len(trace), len(refused)


def test_card_controls(cli, sdk, pack, fixture_path, work):
    source_fixtures = json.loads(fixture_path.read_bytes())
    denied_pack = work / "denied-pack"
    shutil.copytree(pack, denied_pack)
    policy = denied_pack / "develop.star"
    original = policy.read_text()
    controls = [
        ('"inquiry-menu": ["target:progress-hand"]', '"inquiry-menu": []', "undeclared card read"),
        ('"harbor-reply", other, resource', '"harbor-reply", actor, resource', "unexpected card result"),
        ('"modifier", "clinic", [[1,2],[4,1]]', '"modifier", "clinic", [[1,2],[3,0],[4,1]]', "unexpected card result"),
    ]
    for before, after, failure in controls:
        changed = original.replace(before, after, 1)
        require(changed != original, f"Missing card policy mutant for {before}")
        policy.write_text(changed)
        run(cli, "test-cards", denied_pack, fixture_path, cwd=sdk, failure=failure)
    for case in source_fixtures:
        if case["card"] == "quiet-inquiry" and case["phase"] == "inquiry-menu":
            case["targets"] = [99]
    denied_fixture = work / "wrong-target.json"
    denied_fixture.write_text(json.dumps(source_fixtures))
    run(cli, "test-cards", pack, denied_fixture, cwd=sdk, failure="unauthorized target")


def verify(host, sdk, standard, scout, iron, work):
    pack = ROOT / "pack"
    embedded = sdk / "packs" / "cities-and-knights"
    for path in pack.iterdir():
        require(path.read_bytes() == (embedded / path.name).read_bytes(),
                f"The SDK module must contain these exact Cities sources: {path.name}")
    for name, path in (("Host module", host), ("SDK module", sdk), ("Standard", standard), ("Scout", scout),
                       ("Iron World", iron), ("Cities pack", pack)):
        print(f"{name} SHA-256 {digest(path)}", flush=True)

    runner = ROOT / "scripts" / "paired_progress.go"
    guarded = ROOT / "scripts" / "paired_progress_sdk.go"
    trace = ROOT / "scripts" / "paired_progress.star"
    args = [standard, pack / "develop.star", scout, iron, trace]
    plain = json.loads(run("go", "run", "-mod=readonly", runner, *args, cwd=host))
    fixture_path = work / "card-cases.json"
    scoped = json.loads(run("go", "run", "-mod=readonly", runner, guarded, *args, fixture_path, cwd=sdk))
    require(plain == scoped and len(scoped["cards"]) == 26 and scoped["defence"][0] == "three-seat-defence",
            "Scoped and standalone full-state trace digests differ")
    conformance, refusals = compare_model(pack, fixture_path, scoped, work)

    cli = work / "hextler"
    run("go", "build", "-mod=readonly", "-o", cli, "./cmd/hextler", cwd=sdk)
    cities = json.loads(run(cli, "test-cards", pack, fixture_path, cwd=sdk))
    rain = sdk / "cmd" / "hextler" / "testdata" / "rain-signals"
    authored = json.loads(run(cli, "test-cards", rain, rain / "card-cases.json", cwd=sdk))
    require(cities["cardPhases"] == 81 and authored["cardPhases"] == 2, "Incomplete built-in or authored fixture coverage")
    test_card_controls(cli, sdk, pack, fixture_path, work)
    total = sum(row[3] for row in scoped["cards"]) + scoped["defence"][1]
    print(f"27 legal matches in both runners, {total} accepted commands each, exact full-state checkpoints and replay")
    print(f"{conformance} Lean card phase results and {refusals} atomic refusals, {cities['cardPhases']} Cities and {authored['cardPhases']} authored phases")
    print("Both Quayside outcomes, three-seat defence and robber, Iron debit, unauthorized read, wrong responder and price controls passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("host", "sdk", "standard", "scout", "iron"):
        parser.add_argument(name, type=lambda s: Path(s).resolve())
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as work:
        verify(args.host, args.sdk, args.standard, args.scout, args.iron, Path(work))
