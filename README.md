# Hextlers · Cities & Knights

The source repository for the `cities-and-knights` extension to [Hextlers](https://github.com/sneat-games/hextlers). The working title may change before release. This is a trusted, early rule experiment. No marketplace listing or playability claim.

Place a level-one knight at a free corner on your roads, promote it one step at a time or improve a settlement to a city and then a metropolis. A development emits a single event. This pack also supplies the knight and habitation capabilities for [Conquestor](https://github.com/sneat-games/hextlers-ext-conquestor).

Cities & Knights revision 9 plays the [metropolis race](spec/features/cities-and-knights/README.md#req-metropolis) and the [abilities of level three](spec/features/cities-and-knights/README.md#req-level-three) in classic games. The first player at level four of a track puts its metropolis on a city for free, and a rival who reaches level five first takes it. Improvements give no resources unless the host keeps the bonus cards. Earlier games keep the paid metropolis and the rewards described below.

Cities & Knights revision 8 keeps [knights at home](spec/features/cities-and-knights/README.md#req-knights-at-home) ready. A knight inside a settlement, city or metropolis defends against the barbarians without grain and stays ready after the attack. Only Conquestor lets knights enter a home. A knight outside still needs one grain for each defence.

In classic games a knight can be displaced by a stronger one. Its owner then [moves it](spec/features/cities-and-knights/README.md#req-displaced-knights) along their own roads, or takes it back into their supply when no corner is free.

Cities & Knights revision 6 recognises the desert wherever it lands. It has no guild and pays no resource or commodity. With Iron World and Standard pack revision 13, each adjacent city or metropolis collects two iron on a seven before anyone checks hand limits. Standard pays the first iron, then this pack adds the second.

Cities & Knights revision 5 adds [city walls](spec/features/cities-and-knights/README.md#req-walls). Spend two bricks on a city or metropolis to protect two more cards when a seven is rolled. One wall fits each city and each player may have three. Losing the city removes the wall. The companion tests compare 128 wall cases against Lean.

Cities & Knights revision 4 ties production to terrain in new games. When a city or metropolis earns wood, stone or wool, it also earns paper, coin or cloth respectively. Brick, grain and Iron World's iron each yield two of the resource. Buy a Science level with paper, Politics with coin or Trade with cloth. Each new level costs its number in matching goods and grants ordinary supplies. Reach level two on any track to unlock the metropolis upgrade. Check the [guild and improvement rules](spec/features/cities-and-knights/README.md#req-guilds) for the full cost and reward table.

Cities & Knights revision 3 awards Emergency Timber on qualifying event rolls. Science, Politics and Trade correspond to event faces one, two and three. If your matching improvement is at level two, for example, a red die of one through three earns you a card when your slot is empty. Your levels still count if you lose your last city. [Card awards](spec/features/cities-and-knights/README.md#req-events) happen before production. Buying a level earns supplies only.

Cities & Knights revision 7 implements 25 progress cards across three 18-card decks for hosts selecting the deck-enabled interface. The cards use the three improvement tracks for draws and add private play, trade, defence and discard decisions. Point cards reveal on draw. Used and discarded cards return face down to the bottom of their own decks. The original host interface still serves the Emergency Timber trial. See the [deck and card rules](spec/features/cities-and-knights/README.md#req-progress-decks).

| Contract | Source |
| --- | --- |
| Human examples | [cities-and-knights#req:develop](spec/features/cities-and-knights/README.md) |
| Interface | [Manifest](pack/manifest.json) |
| Formal model | [Lean 4](pack/Develop.lean) |
| Policy | [Starlark](pack/develop.star) |
| Conformance | [Tests](scripts/check.py) and [host revision](host.txt) |

## Verify a trusted checkout

Use Go 1.27.3, Lean 4.36.0, Specs Core CLI 0.68.1 and Python 3.10 or later. Give the check a clean Hextlers checkout at [the exact host commit](https://github.com/sneat-games/hextlers-go/tree/df98adfd390d9d9b231ffdfb16336c6422f20439). The first run may download Go dependencies.

```sh
python3 scripts/check.py /path/to/hextlers
```

The check exports the exact host commit into a temporary directory, substitutes this pack, builds the hextler CLI and verifies the selected fingerprint. Lean and Starlark must agree on all 168 development fixtures with five successes. Only 84 ready slots invoke Starlark. The [legacy companion tests](scripts/city_test.go) run in the pinned module and compare 2,056 guild, improvement and metropolis results with Lean, verify examples for two to four seats and reject a changed unlock threshold. The game repository tests its match, room and replay integrations.

For terrain production the check adds 28 comparisons of guilds and complete hand changes, audits the Lean proofs for desert and productive terrain and tests legacy boards. For events, the same check compares 2,592 recipient lists and resulting hands, audits three Lean proofs, checks invalid dice and tests clockwise order for every active seat at two to four players. The game host owns the random draws and the pre-roll decision.

The [progress suite](scripts/progress_test.go) checks the manifest against all 25 modeled card definitions, compares 668 cases with Lean, and plays every action card through its effect. The suite compares draw, supply, promotion, theft, defence, tile eligibility, road endpoints and card debts. It verifies tile odds on placed boards with and without Iron World, and checks that two decks with the same counts yield different cards when their return order differs after serialization and restore. Mutations to the red-die threshold and the paired odds swap must fail. The host supplies setup permutations and bounded theft samples through the immutable match profile.

Run the [paired trace check](scripts/check_paired.py) from a trusted checkout. Supply a clean checkout of the pinned public engine, a disposable export of that same commit with this exact pack in `packs/cities-and-knights`, and the reviewed Standard, Scout and Iron World Starlark files.

| Trace input | Validated commit | Checkout path at that commit |
| --- | --- | --- |
| Hextlers module for standalone evaluation | `df98adfd390d9d9b231ffdfb16336c6422f20439` | Module root |
| Hextlers module for scoped evaluation | `df98adfd390d9d9b231ffdfb16336c6422f20439` | Module root |
| Standard provider | `213ee04a97dff52c4d7d8717dfe8067b0271d4b0` | `pack/standard.star` |
| Scout provider | `8790a8b4e059a7728196ad624d0e5cf6665efd6f` | `pack/choose.star` |
| Iron World bundled source from the pinned Hextlers host | `df98adfd390d9d9b231ffdfb16336c6422f20439` | `packs/iron-world/iron.star` |

Use `git archive` on the same pinned public engine commit to create the second input in a temporary directory. Replace the three files in its `packs/cities-and-knights` directory with the files from this extension's `pack` directory. Export the three Starlark inputs with `git show <commit>:<checkout-path>`, then pass those exact files to the check.

```sh
python3 -B scripts/check_paired.py /path/to/host /scratch/sdk /scratch/standard.star /scratch/scout.star /scratch/iron.star
```

The default `scripts/check.py` uses the companion host in `host.txt` for provider, model and legacy interface checks. The paired check starts legal matches, buys the relevant improvements and draws all 25 cards through the authority. Independent Lean results establish the ordered menus, eligible responders, effects and event payloads. The check compares the actual authority changes with those results and verifies the full-state digest after every command, including after a saved retreat or sampled theft is restored. It checks full and empty Quayside replies and a legal three-seat attack with tied defence and a robber starting off board.

The paired check verifies the Iron World upgrade debit and exercises the supplied Cities pack and the authored Rain Signals example through `hextler test-cards`. It rejects wrong responders, missing iron charges, undeclared hand reads, unauthorized targets, unavailable plays and out-of-range theft inputs. Its report records SHA-256 digests of the provider files and module source inputs so reviewers can compare reruns.

## Contributing

Update the requirement, manifest revision, proofs, policy and counterexamples together. Use a reviewed pull request with green CI. Coordinate changes to the game lock separately after merge. Keep the host pinned to a reviewed main revision. See [the associated rules and engine repository](https://github.com/sneat-games/hextlers-go) for the public host. Source is licensed under [AGPL-3.0-only](LICENSE). No third-party art or branding rights are granted.

## Review evidence

[First review](https://github.com/sneat-games/hextlers-ext-cities-and-knights/commit/c71d4265555ee2c6c0f2bc03a8cc097ebbcf4819#commitcomment-217291708) and [verification](https://github.com/sneat-games/hextlers-ext-cities-and-knights/commit/57cd0f88c22231b9dc7218122c209d586b79f2b8#commitcomment-217291795) by Claude Opus 5.6 on 2026-12-26. Fixed the host pin mismatch, enforced ancestry and checked literal moves and refusal counts. Follow-up checks verify every decision, invalid input and the metric name against an exported host commit. Full host safety, metrics and citation probes live in [the pinned host suite](https://github.com/sneat-games/hextlers-go/blob/df98adfd390d9d9b231ffdfb16336c6422f20439/scripts/check.sh). The CI workflow retains the host’s exact action SHAs. Version labels are omitted to avoid unverified mappings.
