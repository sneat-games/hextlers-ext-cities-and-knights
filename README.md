# Hextlers · Cities & Knights

The source repository for the `cities-and-knights` extension to [Hextlers](https://github.com/sneat-games/hextlers). The working title may change before release. This is a trusted, early rule experiment. No marketplace listing or playability claim.

Place a level-one knight on a vacant site you control, promote it one step at a time or improve a settlement to a city and then a metropolis. A development emits a single event. This pack also supplies the knight and habitation capabilities for [Conquestor](https://github.com/sneat-games/hextlers-ext-conquestor).

Cities & Knights revision 6 recognises the desert wherever it lands. It has no guild and pays no resource or commodity. With Iron World and Standard pack revision 13, each adjacent city or metropolis collects two iron on a seven before anyone checks hand limits. Standard pays the first iron, then this pack adds the second.

Cities & Knights revision 5 adds [city walls](spec/features/cities-and-knights/README.md#req-walls). Spend two bricks on a city or metropolis to protect two more cards when a seven is rolled. One wall fits each city and each player may have three. Losing the city removes the wall. The companion tests compare 128 wall cases against Lean.

Cities & Knights revision 4 ties production to terrain in new games. When a city or metropolis earns wood, stone or wool, it also earns paper, coin or cloth respectively. Brick, grain and Iron World's iron each yield two of the resource. Buy a Science level with paper, Politics with coin or Trade with cloth. Each new level costs its number in matching goods and grants ordinary supplies. Reach level two on any track to unlock the metropolis upgrade. Check the [guild and improvement rules](spec/features/cities-and-knights/README.md#req-guilds) for the full cost and reward table.

Cities & Knights revision 3 awards Emergency Timber on qualifying event rolls. Science, Politics and Trade correspond to event faces one, two and three. If your matching improvement is at level two, for example, a red die of one through three earns you a card when your slot is empty. Your levels still count if you lose your last city. [Card awards](spec/features/cities-and-knights/README.md#req-events) happen before production. Buying a level earns supplies only.

This original Hextlers trial has one card type, one slot per player and no award on event faces four through six. Other progress cards, barbarians and city races remain open.

| Contract | Source |
| --- | --- |
| Human examples | [cities-and-knights#req:develop](spec/features/cities-and-knights/README.md) |
| Interface | [Manifest](pack/manifest.json) |
| Formal model | [Lean 4](pack/Develop.lean) |
| Policy | [Starlark](pack/develop.star) |
| Conformance | [Tests](scripts/check.py) and [host revision](host.txt) |

## Verify a trusted checkout

Use Go 1.27.3, Lean 4.36.0, Specs Core CLI 0.68.1 and Python 3.10 or later. Give the check a clean Hextlers checkout whose origin/main history includes [the pinned host commit](https://github.com/sneat-games/hextlers/tree/892badbc95e16f8582d4790f5406fe2fc4f7c954). The first run may download Go dependencies.

```sh
python3 scripts/check.py /path/to/hextlers
```

The check exports the exact host commit into a temporary directory, substitutes this pack, builds the real hextler CLI and verifies the selected fingerprint against the files here. The host and Starlark together must agree with Lean on all 168 development fixtures with five successes. Only 84 ready slots invoke Starlark. The bundled CLI runs from a temporary host root. Use the Python command above in this repository. A second build deliberately changes the policy and must fail at the expected input. The [companion tests](scripts/city_test.go) also run in the pinned module. They compare 2,056 guild, improvement and metropolis results with Lean, verify examples for two to four seats and reject a changed unlock threshold. The pinned host predates the board hooks. Production integration and replay are tested separately in the game repository. The model's proofs do not cover the runtime. Never run untrusted models on a machine with credentials.

For terrain production the check adds 28 comparisons of guilds and complete hand changes, audits the Lean proofs for desert and productive terrain and tests legacy boards. For events, the same check compares 2,592 recipient lists and resulting hands, audits three Lean proofs, checks invalid dice and tests clockwise order for every active seat at two to four players. The game host owns the random draws and the pre-roll decision.

## Contributing

Update the requirement, manifest revision, proofs, policy and counterexamples together. Use a reviewed pull request with green CI. Coordinate changes to the game lock separately after merge. Keep the host pinned to a reviewed main revision. See [the product record](https://github.com/sneat-games/hextlers/blob/main/docs/progress.md) for milestones and reviews. Source is licensed under [AGPL-3.0-only](LICENSE). No third-party art or branding rights are granted.

## Review evidence

[First review](https://github.com/sneat-games/hextlers-ext-cities-and-knights/commit/c71d4265555ee2c6c0f2bc03a8cc097ebbcf4819#commitcomment-217291708) and [verification](https://github.com/sneat-games/hextlers-ext-cities-and-knights/commit/57cd0f88c22231b9dc7218122c209d586b79f2b8#commitcomment-217291795) by Claude Opus 5.6 on 2026-12-26. Fixed the host pin mismatch, enforced ancestry and checked literal moves and refusal counts. Follow-up checks verify every decision, invalid input and the metric name against an exported host commit. Full host safety, metrics and citation probes live in [the pinned host suite](https://github.com/sneat-games/hextlers/blob/892badbc95e16f8582d4790f5406fe2fc4f7c954/scripts/check.sh). The CI workflow retains the host’s exact action SHAs. Version labels are omitted to avoid unverified mappings.
