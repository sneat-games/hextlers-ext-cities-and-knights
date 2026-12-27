// Run the deterministic legal-start traces with exact copies of the Standard,
// Cities, Scout and Iron World providers in a reviewed host Go module.
package main

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"log"
	"os"
	"strings"

	starjson "go.starlark.net/lib/json"
	"go.starlark.net/starlark"
	"go.starlark.net/syntax"
)

var makeScopedRunner func(fixture string) (runner, observe starlark.Value, save func() error, err error)

type refusalTrace struct {
	Name   string          `json:"name"`
	Card   string          `json:"card"`
	Phase  string          `json:"phase"`
	Before json.RawMessage `json:"before"`
	Step   json.RawMessage `json:"step"`
	Reason string          `json:"reason"`
}

func encodeState(thread *starlark.Thread, state starlark.Value) (string, error) {
	encoded, err := starlark.Call(thread, starjson.Module.Members["encode"], starlark.Tuple{state}, nil)
	if err != nil {
		return "", err
	}
	data, _ := starlark.AsString(encoded)
	return data, nil
}

func stateDigest(thread *starlark.Thread, b *starlark.Builtin, args starlark.Tuple, kw []starlark.Tuple) (starlark.Value, error) {
	var state starlark.Value
	if err := starlark.UnpackPositionalArgs(b.Name(), args, kw, 1, &state); err != nil {
		return nil, err
	}
	data, err := encodeState(thread, state)
	if err != nil {
		return nil, err
	}
	return starlark.String(fmt.Sprintf("%x", sha256.Sum256([]byte(data)))), nil
}

func refusalRecorder(refusals *[]refusalTrace) *starlark.Builtin {
	return starlark.NewBuiltin("reject_progress", func(t *starlark.Thread, b *starlark.Builtin, args starlark.Tuple, kw []starlark.Tuple) (starlark.Value, error) {
		var fn starlark.Callable
		var state, step, runner starlark.Value
		var card, phase, reason string
		if err := starlark.UnpackPositionalArgs(b.Name(), args, kw, 7, &fn, &state, &step, &runner, &card, &phase, &reason); err != nil {
			return nil, err
		}
		before, err := encodeState(t, state)
		if err != nil {
			return nil, err
		}
		_, err = starlark.Call(t, fn, starlark.Tuple{state, starlark.String("step"), step, runner}, nil)
		if err == nil || !strings.Contains(err.Error(), reason) {
			return nil, fmt.Errorf("%s/%s refused %q, got %v", card, phase, reason, err)
		}
		after, err := encodeState(t, state)
		if err != nil {
			return nil, err
		}
		if before != after {
			return nil, fmt.Errorf("%s/%s refusal mutated the authority state", card, phase)
		}
		arguments, err := encodeState(t, step)
		if err != nil {
			return nil, err
		}
		*refusals = append(*refusals, refusalTrace{fmt.Sprintf("%s-%s-refused-%d", card, phase, len(*refusals)+1),
			card, phase, json.RawMessage(before), json.RawMessage(arguments), reason})
		return starlark.None, nil
	})
}

func main() {
	if len(os.Args) != 6 && (makeScopedRunner == nil || len(os.Args) != 7) {
		log.Fatal("usage: paired_progress STANDARD.star CITIES.star SCOUT.star IRON.star TRACE.star [FIXTURE.json]")
	}
	thread := &starlark.Thread{Name: "paired Cities progress traces"}
	thread.SetMaxExecutionSteps(50_000_000)
	read := func(path string) starlark.StringDict {
		policy, err := starlark.ExecFileOptions(&syntax.FileOptions{}, thread, path, nil, nil)
		if err != nil {
			log.Fatal(err)
		}
		return policy
	}
	standard, cities, scout, iron := read(os.Args[1]), read(os.Args[2]), read(os.Args[3]), read(os.Args[4])
	var refusals []refusalTrace
	globals := starlark.StringDict{
		"standard_play": standard["play"], "develop": cities["propose"],
		"scout_choose": scout["choose"], "json": starjson.Module, "scoped_runner": starlark.None,
		"state_digest": starlark.NewBuiltin("state_digest", stateDigest), "observe_progress": starlark.None,
		"reject_progress": refusalRecorder(&refusals),
	}
	save := func() error { return nil }
	if len(os.Args) == 7 {
		runner, observe, writeFixture, err := makeScopedRunner(os.Args[6])
		if err != nil {
			log.Fatal(err)
		}
		globals["scoped_runner"], globals["observe_progress"], save = runner, observe, writeFixture
	}
	for _, name := range []string{"setup", "produce", "offers", "permit", "apply", "event", "limit", "reconcile", "progress"} {
		globals["city_"+name] = cities["city_"+name]
	}
	for _, name := range []string{"setup", "produce", "offers", "permit", "apply"} {
		globals["iron_"+name] = iron[name]
	}
	rows, err := starlark.ExecFileOptions(&syntax.FileOptions{}, thread, os.Args[5], nil, globals)
	if err != nil {
		if ee, ok := err.(*starlark.EvalError); ok {
			log.Fatal(ee.Backtrace())
		}
		log.Fatal(err)
	}
	if err := save(); err != nil {
		log.Fatal(err)
	}
	if len(os.Args) == 7 {
		data, err := json.Marshal(refusals)
		if err != nil {
			log.Fatal(err)
		}
		if err := os.WriteFile(os.Args[6]+".refusals", data, 0600); err != nil {
			log.Fatal(err)
		}
	}
	encoded, err := starlark.Call(thread, starjson.Module.Members["encode"], starlark.Tuple{rows["receipt"]}, nil)
	if err != nil {
		log.Fatal(err)
	}
	if report, ok := starlark.AsString(encoded); ok {
		fmt.Println(report)
	}
}
