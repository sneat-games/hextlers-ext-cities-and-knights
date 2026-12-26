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

For player-placed expansion matches, resolve the six city hooks from the same development module as propose. The host chooses the preset and owns die rolls, turn progression and tile geometry. Keep the original CLI development experiment and fixed fixtures independent of the placed economy.

Each of two to four players starts with zero paper, coin and cloth and three zero improvement levels. No placement award. On the nineteen-tile island weavers supply cloth on tiles 1, 4, 7, 10, 13 and 16. Of the rest, even-numbered wood tiles supply paper and odd-numbered stone tiles supply coin. Farm and Iron World change regular resources but preserve guilds. Whenever a tile produces, each city or metropolis on its corners grants its owner one unit of the guild commodity in addition to normal resources. Two adjacent cities owned by the same seat earn two. A knight or settlement produces no commodity.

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

## Acceptance Criteria

### AC: development

**Given** 7 current pieces, 6 targets, 2 ownership states and 2 slots, **when** all 168 are checked, **then** exactly five succeed. Prove eligibility, refusal safety and one-shot commitment in Lean. Check skipped levels, terminal pieces, enemy sites, repeat use and all five event payloads.

See the [host composition contract](https://github.com/sneat-games/hextlers/blob/892badbc95e16f8582d4790f5406fe2fc4f7c954/spec/features/rule-composition/README.md).

### AC: guilds

**Given** all 19 guilds and each of the four base levels, **when** a tile produces, **then** the 76 typed income cases agree with Lean. Verify mixed owners, repeated ownership and surviving metropolises at two, three and four seats. New placement alone awards no goods.

### AC: improvements

**Given** the three tracks and either city availability, **when** testing current levels zero through five, proposed levels zero through six and balances zero through six, **then** all 1,764 permission and result rows agree with Lean. Check all 216 unlock combinations, a changed threshold, the five-level cap, insufficient funds, replayed and malformed offers, immediate rewards and preservation on city loss. The real host must also run placed games and test turn consumption, selected modules, resources, replay and presentation.

### AC: events

**Given** each pair of die faces, **when** applying the event across three tracks, six levels, living and eliminated seats and empty and occupied slots, **then** Lean and Starlark must agree on recipients in order and all final hands for 2,592 cases. Prove that recipients are alive and have space, that faces four to six grant nothing and that the red threshold is inclusive. Check each starting seat on boards of two to four players, retained levels with no city, a repeated award, an empty result following a previous award, unchanged commodities and invalid die rejection before mutation.

## Open Questions

Placement topology, activation, resource costs, promotion frequency and scoring need M3b playtests.

---
*This document follows the https://specscore.org/feature-specification*
