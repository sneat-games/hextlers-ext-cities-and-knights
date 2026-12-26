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

The source expansion must demonstrate genuine gameplay through the creator API. An empty capability provider would not test that requirement.

## Behavior

#### REQ: develop

The [Cities & Knights requirement](https://github.com/sneat-games/hextlers/blob/892badbc95e16f8582d4790f5406fe2fc4f7c954/docs/requirements.md) covers knight levels, settlements and cities for the attack fixture. Its develop command takes current piece, requested piece, site ownership and transaction slot. The current piece is vacant, 1, 2, 3, settlement, city or metropolis. The requested piece excludes vacant. A digit denotes knight level. A vacant site is already controlled or belongs to an enemy. This experiment assumes legal placement terrain, sufficient resources and the acting player's turn.

Reject spent slots first (spent), then enemy sites (own-site-required), then any pair outside the following transitions (invalid-step). Permit precisely vacant → 1, 1 → 2, 2 → 3, settlement → city and city → metropolis. A success (developed) spends the slot and emits one piece.developed event containing before, after and owner. Count it under cities-and-knights.developments. A refusal leaves the slot unchanged and emits no event. A subsequent fixture can use the resulting piece and a fresh slot. This does not grant another turn.

## Acceptance Criteria

### AC: development

**Given** 7 current pieces, 6 targets, 2 ownership states and 2 slots, **when** all 168 are checked, **then** exactly five succeed. Prove eligibility, refusal safety and one-shot commitment in Lean. Check skipped levels, terminal pieces, enemy sites, repeat use and all five event payloads.

See the [host composition contract](https://github.com/sneat-games/hextlers/blob/892badbc95e16f8582d4790f5406fe2fc4f7c954/spec/features/rule-composition/README.md).

## Open Questions

Placement topology, activation, resource costs, promotion frequency and scoring need M3b playtests.

---
*This document follows the https://specscore.org/feature-specification*
