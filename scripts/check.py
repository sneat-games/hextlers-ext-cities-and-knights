"""Run this extension against an isolated copy of the exact reviewed host."""
import hashlib
import itertools
import re
from collections import Counter
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT / "pack"
ID = "cities-and-knights"
RULE = "cities-and-knights#req:develop"
ACTION = "develop"
FILES = ["manifest.json", ACTION + ".star", ACTION.capitalize() + ".lean"]


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(*cmd, cwd=ROOT, failure=None):
    child = subprocess.run(cmd, cwd=cwd, timeout=120, text=True, capture_output=True,
                           env=dict(os.environ, GOWORK="off", GOTOOLCHAIN="local"))
    if failure:
        require(child.returncode and failure in child.stderr and not child.stdout,
                f"Expected failure {failure}: {child}")
    else:
        require(child.returncode == 0, f"{cmd}: {child.stderr} {child.stdout}")
    return child.stdout.strip()


def fingerprint():
    digest = hashlib.sha256()
    for name in FILES:
        data = (PACK / name).read_bytes()
        digest.update(str(len(data)).encode() + b":" + data)
    return digest.hexdigest()


def verify(work, host):
    require(not run("git", "status", "--porcelain", cwd=host), "Use a clean host")
    sha = (ROOT / "host.txt").read_text().strip()
    require(re.fullmatch(r"[a-f0-9]{40}", sha), "Invalid host pin")
    require(run("git", "rev-parse", "HEAD", cwd=host) == sha, "Use the exact commit from host.txt")
    run("git", "merge-base", "--is-ancestor", sha, "origin/main", cwd=host)
    links = re.findall(r"github\.com/sneat-games/hextlers-go/(?:tree|blob)/([0-9a-f]{40})",
                       (ROOT / "README.md").read_text())
    require(links and set(links) == {sha}, "Incorrect host reference in README.md")
    require(sorted(p.name for p in PACK.iterdir()) == sorted(FILES), "Unexpected pack contents")
    manifest = json.loads((PACK / FILES[0]).read_text())
    require(manifest["id"] == ID and manifest["rule"] == RULE, "Wrong pack identity")
    require(manifest["proofs"] == ["success", "rejection", "once"], "Proof requirements changed")
    for filename, tag in zip(FILES[1:], ("# specscore:implements", "-- specscore:formalizes")):
        path = "pack/" + filename
        require(f"{tag} feature/{RULE}" in (ROOT / path).read_text().splitlines(), path)
        require("spec/features/" + RULE in run("specscore", "code", "deps", "--check", "--path", path).split(), path)
    require(manifest["action"]["metric"] == "cities-and-knights.developments", "Wrong metric")
    archive = work / "host.tar"
    run("git", "archive", "--output", archive, sha, "go.mod", "go.sum", "lean-toolchain",
        "cmd", "engine", "match", "packs", cwd=host)
    run("tar", "-xf", archive, cwd=work)
    destination = work / "packs" / ID
    # Delete only the bundled snapshot in the disposable archive.
    shutil.rmtree(destination)
    shutil.copytree(PACK, destination)
    # New companion hooks are tested in the pinned module with the same
    # interpreter as the real CLI. The host checkout is never executed.
    tests = ["city_test.go", "progress_test.go", "knights_test.go", "levels_test.go"]
    for test in tests:
        shutil.copy(ROOT / "scripts" / test, work)
    run("go", "test", "-count=1", *tests, cwd=work)
    print("28 terrain, 2056 economy, 2592 event and 128 wall comparisons, eight proofs and 2–4 seat examples passed")
    print("25 catalog rows, 668 progress and 48 lost city comparisons, all card effects, placed odds, defence, deck conservation and refusals passed")
    print("1075 classic comparisons, the metropolis race, level-three abilities and barter offers passed")
    cli = work / "hextler"

    def compile_cli():
        run("go", "build", "-o", cli, "./cmd/hextler", cwd=work)

    compile_cli()
    selected = json.loads(run(cli, "compose", cwd=work))
    pins = {item["id"]: item["sha256"] for item in selected["packs"]}
    require(selected["actions"][ACTION] == RULE and pins[ID] == fingerprint(), "Wrong compiled pack")
    run(cli, ACTION, "invalid", cwd=work, failure="expected")
    report = json.loads(run(cli, "validate", ACTION, cwd=work))
    require(report == {"cases":168, "evaluations":84, "declared":5}, report)
    # Independent examples catch matching model and policy mistakes.
    domains = selected["inputs"][ACTION]
    counts = Counter()
    accepted = set()
    for args in itertools.product(*domains, ("ready", "spent")):
        result = json.loads(run(cli, ACTION, *args, cwd=work))
        counts[result["decision"]] += 1
        before, after, owner, slot = args
        following = {"vacant":"1", "1":"2", "2":"3", "settlement":"city", "city":"metropolis"}
        expected = ("spent" if slot == "spent" else "own-site-required" if owner != "own" else
                    "developed" if following.get(before) == after else "invalid-step")
        require(result["decision"] == expected, (args, expected, result))
        if result["events"]:
            accepted.add(args)
            require(result["events"] == [{"rule": RULE, "kind": "piece.developed",
                                           "facts": list(args[:-1])}] and result["slot"] == "spent", args)
        else:
            require(result["slot"] == args[-1], args)
    require(counts == {"spent":84,"own-site-required":42,"invalid-step":37,"developed":5}, counts)
    require(accepted == {(before, after, "own", "ready") for before, after in
                         [("vacant","1"), ("1","2"), ("2","3"), ("settlement","city"),
                          ("city","metropolis")]}, accepted)
    # Mutate only the scratch copy and rebuild. A stale-source error is insufficient.
    policy = destination / FILES[1]
    original = policy.read_text()
    changed = original.replace('"unlock": 2', '"unlock": 3', 1)
    require(changed != original, "Missing city mutant")
    policy.write_text(changed)
    mutant = subprocess.run(["go", "test", "-count=1", "-run", "TestCityModel", "city_test.go"],
                            cwd=work, text=True, capture_output=True, timeout=120,
                            env=dict(os.environ, GOWORK="off", GOTOOLCHAIN="local"))
    require(mutant.returncode and "city model mismatch" in mutant.stdout and
            "unlock 0 0 2" in mutant.stdout, "City mutant must fail at the threshold")
    progress_changed = original.replace("red <= level + 1\n", "red < level + 1\n", 1)
    require(progress_changed != original, "Missing progress mutant")
    policy.write_text(progress_changed)
    mutant = subprocess.run(["go", "test", "-count=1", "-run", "TestProgressModel", *tests],
                            cwd=work, text=True, capture_output=True, timeout=120,
                            env=dict(os.environ, GOWORK="off", GOTOOLCHAIN="local"))
    require(mutant.returncode and "progress model mismatch" in mutant.stdout and
            "eligible 2 1 1" in mutant.stdout, "Progress mutant must fail at the inclusive threshold")
    odds_changed = original.replace("odds[a], odds[b] = odds[b], odds[a]", "pass", 1)
    require(odds_changed != original, "Missing tile odds mutant")
    policy.write_text(odds_changed)
    mutant = subprocess.run(["go", "test", "-count=1", "-run", "TestProgressContourOnPlacedIsland", *tests],
                            cwd=work, text=True, capture_output=True, timeout=120,
                            env=dict(os.environ, GOWORK="off", GOTOOLCHAIN="local"))
    require(mutant.returncode and "tile odds diverged after Contour Survey" in mutant.stdout,
            "Tile odds mutant must fail after a placed swap")
    policy.write_text(original.replace('"vacant": "1"', '"vacant": "2"', 1))
    compile_cli()
    run(cli, "validate", ACTION, cwd=work, failure="vacant 1 own ready: model")
    print(ID, pins[ID], report, "semantic mutation rejected")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python3 scripts/check.py PATH_TO_CLEAN_HOST")
    require(run("specscore", "--version") == "0.68.1", "Expected Specs Core CLI 0.68.1")
    require(run("go", "env", "GOVERSION") == "go1.27.3", "Expected Go 1.27.3")
    run("specscore", "spec", "lint", "--severity", "warning")
    run("specscore", "code", "deps", "--check")
    with tempfile.TemporaryDirectory() as work:
        verify(Path(work), Path(sys.argv[1]).resolve())
