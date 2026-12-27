---
format: https://specscore.org/feature-specification
status: Implementing
---

# Feature: Cities & Knights development

> [SpecsCore.**Studio**](https://specscore.studio): | [Explore](https://specscore.studio/app/github.com/sneat-games/hextlers-ext-cities-and-knights/spec/features/cities-and-knights?op=explore) | [Edit](https://specscore.studio/app/github.com/sneat-games/hextlers-ext-cities-and-knights/spec/features/cities-and-knights?op=edit) | [Ask question](https://specscore.studio/app/github.com/sneat-games/hextlers-ext-cities-and-knights/spec/features/cities-and-knights?op=ask) | [Request change](https://specscore.studio/app/github.com/sneat-games/hextlers-ext-cities-and-knights/spec/features/cities-and-knights?op=request-change) |
**Status:** Implementing
**Source Ideas:** —

## Summary

Place and promote knights and improve structures through the public gameplay contract.

## Problem

Players need a reason to build cities, a way to see what they earn and a predictable path from city to metropolis. A creator needs to be able to override all the rules for this economic choice together.

## Behavior

#### REQ: develop

The [Cities & Knights requirement](https://github.com/sneat-games/hextlers/blob/892badbc95e16f8582d4790f5406fe2fc4f7c954/docs/requirements.md) covers knight levels, settlements and cities for the attack fixture. Its develop command takes current piece, requested piece, site ownership and transaction slot. The current piece is vacant, 1, 2, 3, settlement, city or metropolis. The requested piece excludes vacant. A digit denotes knight level. A vacant site is already controlled or belongs to an enemy. This experiment assumes legal placement terrain, sufficient resources and the acting player's turn.

Reject spent slots first (spent), then enemy sites (own-site-required), then any pair outside the following transitions (invalid-step). Permit precisely vacant → 1, 1 → 2, 2 → 3, settlement → city and city → metropolis. A success (developed) spends the slot and emits one piece.developed event containing before, after and owner. Count it under cities-and-knights.developments. A refusal leaves the slot unchanged and emits no event. A subsequent fixture can use the resulting piece and a fresh slot. This does not grant another turn.

#### REQ: guilds

The game session loader requires `propose(before, after, owner)` and every callback below in the same Starlark module, even for Standard or a fixed board. The caller handles the transaction slot. The proposal takes three strings, requires `"own"` for ownership and returns `developed`, `own-site-required` or `invalid-step`.

Only expansion matches with player placement use the city callbacks during play. In each signature, `s` is the game state. Seats start at 1. Offers, permission checks and purchases use the active seat `s["p"]`. Event awards begin there too. Setup, event resolution, production, purchase and reconciliation update the state in place. The host ignores their return values.

- `city_setup(s)` sets up `cityRules`, one wall entry per site in `walls`, one guild per tile in `guilds` and three integers per seat in each of `goods` and `levels`. Row zero in both seat tables is an empty list. When the game has a cost table, setup also records the two-brick price in `s["cost"]["wall"]` as `[0, 0, 2, 0, 0, 0]`.
- `city_event(s, red, event)` resolves the red and event dice. `city_produce(s, i)` pays the city bonus for the producing tile at zero-based index `i`.
- `city_offers(s)` lists candidate improvements and walls. `city_permit(s, m)` returns a boolean for each candidate move `m`. It checks improvements, walls and metropolis upgrades and returns true for unrelated actions. `city_apply(s, m)` buys an approved improvement or wall.
- `city_reconcile(s)` removes unsupported walls after ordinary board changes. `city_limit(s, p)` gives the safe hand size for seat `p` on a seven.

Offer at most one `["improve", track, level]` per track and one `["wall", vertex]` per vertex. Track indices 0, 1 and 2 mean Science, Politics and Trade respectively. The level is the next integer from 1 through 5. The vertex is a zero-based site index.

The host chooses the preset and owns die rolls, turn progression and tile geometry. Keep the original CLI development experiment and fixed fixtures independent of the placed economy.

Each of two to four players starts with zero paper, coin and cloth and three zero improvement levels. This pack pays no bonus during placement. Standard handles the starting resources and calls `city_produce` once for each producing tile during play.

On a board with six resource slots and terrain data, read the terrain ID from the first field of each row after applying terrain changes. The unnumbered desert `[-1, 0]` has no guild and produces nothing. Even a direct call to `city_produce` on desert must leave every hand unchanged. With Iron World and Standard pack revision 13, the selected location is an iron mountain `[3, 7]`. On seven, Standard calls the production hook for the mountain before calculating any discard. The expansion pays one additional iron per adjacent city or metropolis, without awarding a commodity. Only the terrain ID determines the bonus. Older profiles retain their original production number.

On productive terrain, Standard pays one matching resource per adjacent settlement, city or metropolis. For each adjacent city or metropolis the expansion pays its owner exactly one additional card, even on another player's turn. Knights and settlements earn no bonus. Two cities on the same tile earn two bonuses, including when both belong to the same seat.

| Terrain and resource ID | Guild ID | Total city or metropolis income |
| --- | --- | --- |
| Desert (−1) | −1 | No resources or commodities |
| Wood (0) | 0 | One wood and one paper |
| Stone (1) | 1 | One stone and one coin |
| Brick (2) | −1 | Two brick |
| Iron (3) in Iron World | −1 | Two iron |
| Grain (4) | −1 | Two grain |
| Wool (5) | 2 | One wool and one cloth |

Guild −1 means no commodity. Older boards with fewer resource slots and fixtures without terrain retain their positional guilds. On those boards tile indices 1, 4, 7, 10, 13 and 16 grant cloth. The remaining even indices grant paper and odd indices grant coin.

#### REQ: improvements

The active player spends one action to buy the exact next level (one to five) on one track. Require a surviving city or metropolis and pay the new level in the matching commodity. Do not charge ordinary resources. Each purchased level immediately grants the supplies below. The host displays prices, rewards and the threshold from cityRules.

| Track | Pay in | Immediate reward |
| --- | --- | --- |
| Science | Paper | One wood and one stone |
| Politics | Coin | Two stone |
| Trade | Cloth | Three wood |

Retain goods and levels after losing the last city, and pause improvements until another city or metropolis is present. A level of two or higher on any single track unlocks ordinary city-to-metropolis proposals for that player, still subject to the existing board and cost checks. Lower levels across different tracks do not combine. The player still pays the existing metropolis cost. Other actions pass this filter unchanged.

#### REQ: events

Before each expansion production step, the host calls `city_event(s, red, event)` once with the red die and the event die from the recorded roll. Validate both as integers from one to six before changing any state. Science corresponds to event face one, Politics to two and Trade to three. Faces four through six award no cards in this trial.

Start with the active player and go clockwise once, wrapping from the last seat to seat one. Give one Emergency Timber card to each living seat with an empty slot, a level of one through five on the matching track and a red die no higher than its level plus one. The score must be positive. Retained levels count even after the last city falls. An improvement purchase itself grants no card. A seat can hold only one card.

Replace `awards` on every roll with the ordered list of actual recipients, empty if nobody qualifies. Change only that list and the newly filled slots in `cards`. The host handles when a player can use the card.

#### REQ: walls

Offer `["wall", vertex]` on a player's own city or metropolis. Require two bricks, a site with no wall and fewer than three walls in use by that player. Charge the bricks once in `city_apply` and record the owner at that vertex in `walls`. Other players' walls use their own allowance. Walls score no points.

The host asks `city_limit(s, seat)` for that seat’s safe hand size on seven. Start at seven cards and add two per wall. Reconcile after board changes. Keep the wall when promoting a city, and clear it immediately if the building falls, loses city status or changes hands. The owner can then build another wall.

## Acceptance Criteria

### AC: development

**Given** 7 current pieces, 6 targets, 2 ownership states and 2 slots, **when** all 168 are checked, **then** exactly five succeed. Prove eligibility, refusal safety and one-shot commitment in Lean. Check skipped levels, terminal pieces, enemy sites, repeat use and all five event payloads.

See the [host composition contract](https://github.com/sneat-games/hextlers/blob/892badbc95e16f8582d4790f5406fe2fc4f7c954/spec/features/rule-composition/README.md).

### AC: guilds

**Given** the desert and six productive terrain types at four base levels, **when** the production hook runs, **then** all 28 guild IDs and changes across six resources and three commodities agree with Lean. Prove that the desert has no guild and pays nothing at any level. Prove that a productive tile grants one bonus card for a city or metropolis and zero otherwise. Check that direct desert production preserves every hand while brick, iron and grain still yield their second resource. Verify mixed owners, repeated ownership, knights and metropolises at two, three and four seats. Setup pays no bonus. Check all 76 legacy income cases across 19 tiles and four base levels, including separate examples of a four-slot board with terrain and a six-slot fixture without terrain.

### AC: improvements

**Given** the three tracks and either city availability, **when** testing current levels zero through five, proposed levels zero through six and balances zero through six, **then** all 1,764 permission and result rows agree with Lean. Check all 216 unlock combinations, a changed threshold, the five-level cap, insufficient funds, replayed and malformed offers, immediate rewards and preservation on city loss. The real host must also run placed games and test turn consumption, selected modules, resources, replay and presentation.

### AC: events

**Given** each pair of die faces, **when** applying the event across three tracks, six levels, living and eliminated seats and empty and occupied slots, **then** Lean and Starlark must agree on recipients in order and all final hands for 2,592 cases. Prove that recipients are alive and have space, that faces four to six grant nothing and that the red threshold is inclusive. Check each starting seat on boards of two to four players, retained levels with no city, a repeated award, an empty result following a previous award, unchanged commodities and invalid die rejection before mutation.

### AC: walls

**Given** every combination of ownership, four building levels, zero to three other walls and zero to three bricks, **when** offering, buying or losing a wall, **then** Lean and Starlark agree on 128 decisions, balances, hand limits and retention outcomes. Prove an accepted purchase raises protection by two to at most thirteen and spends exactly two bricks. Reject duplicate sites and malformed indices. Check another owner’s hand and walls remain unchanged.

## Open Questions

Placement topology, activation, resource costs, promotion frequency and scoring need M3b playtests.

---
*This document follows the https://specscore.org/feature-specification*
