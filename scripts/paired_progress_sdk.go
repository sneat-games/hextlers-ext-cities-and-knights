// Build together with paired_progress.go inside a host that provides CardPolicy.
package main

import (
	"encoding/json"
	"fmt"
	"os"

	"github.com/sneat-games/hextlers/packs"
	starjson "go.starlark.net/lib/json"
	"go.starlark.net/starlark"
)

type fixtureFact struct {
	packs.CardRead
	Value json.RawMessage `json:"value"`
}

type effectFixture struct {
	Name      string           `json:"name"`
	Card      string           `json:"card"`
	Phase     string           `json:"phase"`
	Command   json.RawMessage  `json:"command"`
	Actor     int              `json:"actor"`
	Responder int              `json:"responder"`
	Targets   []int            `json:"targets"`
	Values    []fixtureFact    `json:"values"`
	Want      json.RawMessage  `json:"want"`
	WantReads []packs.CardRead `json:"wantReads"`
}

type effectTrace struct {
	effectFixture
	Group  int             `json:"group"`
	Before json.RawMessage `json:"before"`
	After  json.RawMessage `json:"after"`
	Step   json.RawMessage `json:"step"`
}

func init() { makeScopedRunner = scopedRunner }

func starJSON(thread *starlark.Thread, value starlark.Value) (json.RawMessage, error) {
	encoded, err := starlark.Call(thread, starjson.Module.Members["encode"], starlark.Tuple{value}, nil)
	if err != nil {
		return nil, err
	}
	data, _ := starlark.AsString(encoded)
	return json.RawMessage(data), nil
}

func scopedRunner(path string) (starlark.Value, starlark.Value, func() error, error) {
	selected, err := packs.Compose(packs.Default)
	if err != nil {
		return nil, nil, nil, err
	}
	policy, err := selected.CardPolicy("develop")
	if err != nil {
		return nil, nil, nil, err
	}
	var fixtures []effectFixture
	var traces []effectTrace
	var before, action json.RawMessage
	group, first := 0, 0
	observe := starlark.NewBuiltin("observe_progress", func(thread *starlark.Thread, b *starlark.Builtin, args starlark.Tuple, kwargs []starlark.Tuple) (starlark.Value, error) {
		var stage string
		var state, step starlark.Value
		if err := starlark.UnpackPositionalArgs(b.Name(), args, kwargs, 3, &stage, &state, &step); err != nil {
			return nil, err
		}
		switch stage {
		case "before":
			group++
			first = len(traces)
			var err error
			before, err = starJSON(thread, state)
			if err != nil {
				return nil, err
			}
			action, err = starJSON(thread, step)
			return starlark.None, err
		case "after":
			if first != len(traces) {
				after, err := starJSON(thread, state)
				if err != nil {
					return nil, err
				}
				for i := first; i < len(traces); i++ {
					traces[i].After = after
				}
			}
			return starlark.None, nil
		default:
			return nil, fmt.Errorf("unknown observation stage %q", stage)
		}
	})
	runner := starlark.NewBuiltin("scoped_runner", func(thread *starlark.Thread, b *starlark.Builtin, args starlark.Tuple, kwargs []starlark.Tuple) (starlark.Value, error) {
		var f effectFixture
		var command starlark.Value
		var targets *starlark.List
		var source starlark.Callable
		if err := starlark.UnpackPositionalArgs(b.Name(), args, kwargs, 7, &f.Card, &f.Phase, &command, &f.Actor, &f.Responder, &targets, &source); err != nil {
			return nil, err
		}
		f.Name = fmt.Sprintf("%s-%s-%d", f.Card, f.Phase, len(fixtures)+1)
		f.Targets, f.Values, f.WantReads = []int{}, []fixtureFact{}, []packs.CardRead{}
		for i := 0; i < targets.Len(); i++ {
			var seat int
			if err := starlark.AsInt(targets.Index(i), &seat); err != nil {
				return nil, err
			}
			f.Targets = append(f.Targets, seat)
		}
		data, err := starJSON(thread, command)
		if err != nil {
			return nil, err
		}
		f.Command = data
		audience := packs.CardAudience{Actor: f.Actor, Responder: f.Responder, Targets: f.Targets}
		result, err := policy.Apply(f.Card, f.Phase, data, audience, func(request packs.CardRead) (json.RawMessage, error) {
			value, err := starlark.Call(thread, source, starlark.Tuple{starlark.String(request.Need), starlark.MakeInt(request.Seat)}, nil)
			if err != nil {
				return nil, err
			}
			raw, err := starJSON(thread, value)
			if err != nil {
				return nil, err
			}
			f.WantReads = append(f.WantReads, request)
			f.Values = append(f.Values, fixtureFact{request, raw})
			return raw, nil
		})
		if err != nil {
			return nil, fmt.Errorf("%s: %w", f.Name, err)
		}
		f.Want = result
		fixtures = append(fixtures, f)
		traces = append(traces, effectTrace{effectFixture: f, Group: group, Before: before, Step: action})
		return starlark.Call(thread, starjson.Module.Members["decode"], starlark.Tuple{starlark.String(result)}, nil)
	})
	return runner, observe, func() error {
		data, err := json.Marshal(fixtures)
		if err != nil {
			return err
		}
		if err := os.WriteFile(path, data, 0600); err != nil {
			return err
		}
		data, err = json.Marshal(traces)
		if err != nil {
			return err
		}
		return os.WriteFile(path+".traces", data, 0600)
	}, nil
}
