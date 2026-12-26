# Hextlers · Cities & Knights

The source repository for the `cities-and-knights` extension to [Hextlers](https://github.com/sneat-games/hextlers). The working title may change before release. This is a trusted, early rule experiment. No marketplace listing or playability claim.

Place a level-one knight on a vacant site you control, promote it one step at a time or improve a settlement to a city and then a metropolis. A development emits a single event. This pack also supplies the knight and habitation capabilities for [Conquestor](https://github.com/sneat-games/hextlers-ext-conquestor). Costs, trade and a full board remain future work.

| Contract | Source |
| --- | --- |
| Human examples | [cities-and-knights#req:develop](spec/features/cities-and-knights/README.md) |
| Interface | [Manifest](pack/manifest.json) |
| Formal model | [Lean 4](pack/Develop.lean) |
| Policy | [Starlark](pack/develop.star) |
| Conformance | [Tests](scripts/check.py) and [host revision](host.txt) |

## Verify a trusted checkout

Use Go 1.27.3, Lean 4.36.0, Specs Core CLI 0.68.1 and Python 3.10 or later. Give the check a clean Hextlers checkout at [the exact host commit](https://github.com/sneat-games/hextlers/tree/892badbc95e16f8582d4790f5406fe2fc4f7c954). The first run may download Go dependencies.

```sh
python3 scripts/check.py /path/to/hextlers
```

The check copies the host into a temporary directory, substitutes this pack, builds the real hextler CLI and verifies the selected fingerprint against the files here. Lean and Starlark must agree on all 168 development fixtures with five successes. A second build deliberately changes the policy and must fail at the expected input. The model's proofs do not cover the runtime. Never run untrusted models on a machine with credentials.

## Contributing

Update the requirement, manifest revision, proofs, policy and counterexamples together. Use a reviewed pull request with green CI. Coordinate changes to the game lock separately after merge. Keep the host pinned to a reviewed main revision. See [the product record](https://github.com/sneat-games/hextlers/blob/main/docs/progress.md) for milestones and reviews. Source is licensed under [AGPL-3.0-only](LICENSE). No third-party art or branding rights are granted.
