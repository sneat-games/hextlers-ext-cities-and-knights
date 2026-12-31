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

The [Cities & Knights requirement](https://github.com/sneat-games/hextlers/blob/c6bfe56e67f39297e779113d5cc04ad7ec7aa2a0/docs/requirements.md) covers knight levels, settlements and cities for the attack fixture. Its develop command takes current piece, requested piece, site ownership and transaction slot. The current piece is vacant, 1, 2, 3, settlement, city or metropolis. The requested piece excludes vacant. A digit denotes knight level. A vacant site is already controlled or belongs to an enemy. This experiment assumes legal placement terrain, sufficient resources and the acting player's turn.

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

Classic games follow the [metropolis](#req-metropolis) requirement instead of the rewards and the paid upgrade above.

#### REQ: metropolis

A game whose state has `classic: true` follows this requirement. Standard sets the field before `city_setup`. Every other game keeps the rewards, the level-two unlock and the paid metropolis, and gets none of the state below.

An improvement costs only its commodities, one to five of the matching kind, and gives no resources. With `bonusCards: true` in the state, a choice of the host at the start, it still gives the reward of its track from [improvements](#req-improvements), as far as the supply of 19 cards of each kind allows. Nothing else in this requirement depends on that choice. The paid upgrade from city to metropolis is always refused. `cityRules` states the rewards in force and an unlock level of six, which no track has.

There are three metropolises, one per track. The first player to reach level four takes it at once, free of charge, and chooses which of their cities without a metropolis receives it. Another player who reaches level four later gets nothing. The first player to reach level five keeps it for ever. If someone else holds it at level four, it moves: the old site is an ordinary city again and the buyer places it on a city of their own. A holder who goes from four to five keeps it on the same city.

For example, Ann reaches Science four and puts the metropolis on her second city, which is now worth four points. Ben reaches Science four and gets nothing. Ben then reaches level five before Ann: her city is worth two points again, and one of his is worth four.

Buying level four or five needs a city without a metropolis, or the metropolis of the same track. This holds even if the purchase would not win the metropolis.

Offer `["improve", track, level]` for an ordinary level. For a level that wins the metropolis, offer `["improve", track, level, site]` once for each city that can receive it, also if there is only one. The purchase, the level and the placement are one command, so no further decision is pending. `metropolises` lists the site for each track, or −1. The site has building level three. It scores four points in total, produces like a city, counts once for the threat and cannot be pillaged. A city keeps its wall and knights when it wins or loses a metropolis.

#### REQ: level-three

In a classic game each track has a permanent ability from level three.

- Science: after a roll other than seven, a living player whom production gave no card at all takes one resource of their choice from the supply. The roll of any player counts, and so does a robber or an empty supply as the reason. Ask the players clockwise from the roller, before the roller acts. The phase is `relief` and its moves are `["progress-kind", resource]` for each resource with cards left. The last move is always `["progress-pass"]`, because the seat may decline. A timeout takes the first kind, or passes if none is left.
- Trade: two equal commodities buy one other commodity or one resource, any number of times in the player's own turn. Resources keep their rates.
- Politics: ordinary promotion to the top rank, as in [defence and activation](#req-defence-progress).

Levels stay after the loss of the last city, and so do these abilities.

#### REQ: events

Before each expansion production step, the host calls `city_event(s, red, event)` once with the red die and the event die from the recorded roll. Validate both as integers from one to six before changing any state. Science corresponds to event face one, Politics to two and Trade to three. Faces four through six award no cards in this trial.

Start with the active player and go clockwise once, wrapping from the last seat to seat one. Give one Emergency Timber card to each living seat with an empty slot, a level of one through five on the matching track and a red die no higher than its level plus one. The score must be positive. Retained levels count even after the last city falls. An improvement purchase itself grants no card. A seat can hold only one card.

Replace `awards` on every roll with the ordered list of actual recipients, empty if nobody qualifies. Change only that list and the newly filled slots in `cards`. The host handles when a player can use the card.

#### REQ: walls

Offer `["wall", vertex]` on a player's own city or metropolis. Require two bricks, a site with no wall and fewer than three walls in use by that player. Charge the bricks once in `city_apply` and record the owner at that vertex in `walls`. Other players' walls use their own allowance. Walls score no points.

The host asks `city_limit(s, seat)` for that seat’s safe hand size on seven. Start at seven cards and add two per wall. Reconcile after board changes. Keep the wall when promoting a city, and clear it immediately if the building falls, loses city status or changes hands. The owner can then build another wall.

#### REQ: progress-decks

In a deck-enabled match, build the three decks in manifest order, with consecutive copies of each card, then apply one independent permutation of the 18 indices per deck. Reject invalid setup before dealing. Science, Politics and Commerce correspond to event faces one, two and three. Visit living players clockwise from the roller. A positive matching level grants a draw when the red die is at most that level plus one, including on seven. An empty deck grants nothing. Resolve the event, any defence and progress choices before production and the seven workflow.

Each remaining deck is an ordered queue of small integers. The integer is the zero-based type position within that discipline in the pinned catalog. Remove from the front and append returned cards at the back. The queue length supplies the remaining count. Retaining equal quantities of each type in a different order can change the next award. Private hands and public reveals use the stable card IDs.

A draw adds the top card to its recipient's private hand, except point cards reveal immediately and score publicly. Only their holder can play or discard unrevealed cards. An eligible card may be used on the turn it arrived. Dialwright is the only pre-roll card. Every other unrevealed card is playable in the action phase, with no numerical play limit. Playing consumes the card even when a permitted effect produces no benefit. Played and discarded cards return to the bottom of their own decks. Point cards stay outside hand counts, discard and theft. A holder above four must discard immediately when it is someone else's turn. The active player can remain above four through the action phase and must discard to four before the next turn.

The provider's `city_progress(s, op, arg)` hook handles initialization, legal choices, card effects, score contributions, price modifiers and mandatory private decisions. The host resolves the immutable provider at setup. A deck-enabled match always offers the same-duration pre-roll window. Public state includes hand counts, revealed point cards, played-card identity, merchant and robber locations and the pending decision phase and seat. Hands, deck order, remaining private options and random bounds are authority state. Only the authenticated decision maker sees the options. Inspection options carry the exact quantities of their permitted cards. An expiry selects index zero in the same authoritative menu. Where theft requires randomness, the authority supplies one uniform index per nonempty victim hand in clockwise order. It records that input for deterministic replay. The pack rejects invalid inputs and owns no random stream.

An award counts once at removal from a deck and records its seat in order, even if it immediately reveals or must be discarded. A play counts once at removal from its holder's hand and records the played ID before resolving selections. A refusal, discard or follow-up choice adds no play. Public award facts omit hidden card identities.

`progressPlayed` records the most recent accepted play within the current pre-roll window or current action phase. Clear it at the next turn's pre-roll window, on a roll, when the robber moves after a seven or a chase, and when a knight is displaced by a move. Count accepted progress-play commands and use their accepted IDs as event payloads, including consecutive plays of the same card.

Pass the private mutable state to the hook and commit it only on success. Write operations below return that state after applying their changes. The caller uses the returned values of queries and can ignore write return values. An unknown operation fails.

| Operation | Argument | Contract |
| --- | --- | --- |
| `catalog` | `None` | Query the ordered `[id, name, discipline, copies, timing]` rows. The state may be `None`. |
| `init` | Three lists of deck indices | Initialize the deck state after normal placed board and city setup. Order is Science, Politics, Commerce. |
| `begin` | `None` | Start the active seat's private pre-roll window with `["wait"]` at index zero. |
| `dice` | `[white, red, event]` | Return the effective dice, applying the seat's Dialwright selection if present and preserving the independently supplied event face. |
| `roll` | Effective `[white, red, event]` | Resolve the event before production. May set a dedicated `progressPhase`, `p` and private `menu` while awards or responses are pending. |
| `seven` | `None` | After any seven production and ordinary discard, start the robber choice when enabled. |
| `displaced` | `[owner, corner, [knight, rank]]` | In a classic game, let the owner of a [displaced knight](#req-displaced-knights) choose its corner. Standard has already moved the attacker. |
| `relief` | Cards received per seat | In a classic game, start the choices of [Science level three](#req-level-three) after production. |
| `choices` | `None` | Return distinct `["progress-play", id]` moves for the ordinary action phase. A classic game adds `["progress-barter"]` while offers of Quayside Barter are open. |
| `step` | `[move, samples]` | Validate and apply the selected menu move and any required theft sample indices. Use an empty sample list when no bounds are present. Restore the turn actor when pending progress decisions clear. |
| `end` | `None` | Ask an over-cap holder to discard, or expire turn modifiers. The caller invokes this again after forced discards before rotating. |
| `score` | `None` | Add public revealed, merchant and defence points to freshly rebuilt building scores. |
| `finish` | Eliminated seat index | Recycle that seat's held cards and clear its merchant control. |
| `rates` | Ordinary quote vector | Return a same-width vector with eligible merchant and fleet rates lowered. |
| `price` | `[move, ordinaryPrice]` | Return the same-width price vector, including a clinic discount for a city upgrade. |
| `applied` | Completed ordinary move | Consume applicable modifiers and update promotion and readiness records after a successful ordinary move. |
| `block` | Tile index | Return whether the robber suppresses production on that tile. |

Use the existing profile and its legacy Emergency Timber slot where no deck setup was supplied. The card declarations, played card and award facts describe the deck-enabled provider. Declared cards are distinguished by local ID in `progress-play` and manifest order is the replay-stable catalog order.

#### REQ: scoped-card-effects

Each declared card phase names its exact read needs in `CARD_REQUIREMENTS`. Menus and resolutions use the same `card_effect(card, phase, command, read)` as offline author fixtures. The command carries the effect's actor, the current decision seat, the authorized move and the target seats already resolved by the provider for that phase. A menu query has no selected move. The selected Cities provider resolves subjects from the live phase and the previously validated menu, including responder handoffs. The runtime checks the declared token and current audience before loading a fact. The standalone authority applies the same checks to the same effect code.

`card_effect` returns a menu, a point reveal or an effect plan. Its plan contains bounded game operations, an optional pending decision and any sequential obligations. A play or reveal carries `[kind, cardID, metric, increment]` using `progress.played` or `progress.revealed`, the corresponding `progress.cards.played` or `progress.cards.revealed` metric, and an increment of one. A follow-up decision does not emit another card event. The provider validates and applies that result inside the original transaction. It retains the deck order and player state in the existing game record. It can accept a runtime runner as the fourth argument to `city_progress`. The runner receives the local card and phase, detached command, actor, responder, resolved targets and lazy two-argument fact source. Its read gate admits only the scoped data needed by the selected phase. The fact source is callable by the authority after authorization and never passed to `card_effect` directly.

Tithe Audit asks for resources and commodities of the one selected opponent. Quiet Inquiry asks for that opponent's progress hand only. Their private choices are projected to the inspector. Blind requisitions obtain only the count of the chosen kind for each eligible opponent. A blind theft receives the card kind resolved from the authority's bounded sample and that opponent's ordinary hand. Its selection menu carries no rival card identity. Authorization and result disclosure are separate checks.

#### REQ: science-cards

| Card | Copies | Resolution |
| --- | ---: | --- |
| Dialwright | 2 | Before production dice are rolled, choose both faces. Keep the separately rolled event face. |
| Hoistwright | 2 | Reduce the price of the next improvement this turn by one matching good, to a minimum of zero. In a classic game two copies serve the next two improvements, one each. |
| Bastion Works | 1 | Place one legal wall on an owned city or metropolis without paying the brick cost. |
| Contour Survey | 2 | Exchange two different numbers from 3, 4, 5, 9, 10 and 11. Move each number's probability dots with it. Resource, robber and Iron World's seven remain on their respective tiles. |
| Catchment | 2 | Receive two grain per distinct field touching an owned building, limited by the grain available in supply. |
| Ward Clinic | 2 | Limit the next legal city upgrade this turn to one grain and two stone while keeping its other costs, including Iron World's mandatory iron. Multiple clinics do not reduce that price. In a classic game two copies serve the next two upgrades, one each. |
| Quarry Charter | 2 | Receive two stone per distinct mountain touching an owned building, limited by the stone available in supply. |
| Paver Crews | 2 | Place up to two legal connected roads for free. Recheck access and stock after each road. |
| Forge Tutors | 2 | Promote up to two distinct eligible owned knights for free. Respect the per-turn restriction, rank stock and top-rank prerequisite. |
| Public Archive | 1 | Reveal on draw for one point. |

#### REQ: commerce-cards

| Card | Copies | Resolution |
| --- | ---: | --- |
| Quayside Barter | 2 | Pick an ordinary resource to offer to a living opponent. Their private reply chooses a commodity, when available. Settle both transfers atomically. With no commodity, preserve both hands. An opponent receives at most one such offer per turn. |
| Tithe Audit | 2 | Choose one higher-scoring opponent. Privately inspect the quantities of each resource and commodity they hold, then take two cards of those kinds if available. |
| Market Steward | 6 | Place or move the merchant to productive land bordering an owned building. Control gives one point and a two-for-one rate on that tile's resource. Previous control and its point and rate end together. |
| Convoy License | 2 | Select one resource or commodity for a two-for-one rate this turn. The rate applies repeatedly until the turn ends. |
| Bulk Requisition | 4 | Choose a resource and take up to two of it from each living opponent. |
| Guild Requisition | 2 | Choose a commodity and take one from each living opponent who has it. |

In a classic game the offers of Quayside Barter may be spread over the turn. The private menu ends with `["progress-later"]`, which keeps the remaining offers open. `["progress-barter"]` in the ordinary menu returns to them. This is not another play of the card. If the player runs out of resources, the remaining offers stay open as well. A pass gives the remaining offers up, and the end of the turn does too. Each copy allows one offer to every opponent, and a second copy waits while the first still has an offer to a living opponent.

In a classic game Market Steward may also place the merchant on the desert beside an owned building. The private menu lists that tile after the productive ones. Control gives the point there, but no rate.

#### REQ: politics-cards

| Card | Copies | Resolution |
| --- | ---: | --- |
| Right of Way | 2 | Remove a road whose owner has no other road, building or knight at one of its endpoints. Other owners' pieces do not affect that test. Return it to its owner's stock. The active owner may immediately build one legal road at no cost. |
| Mustering Call | 2 | Activate all the player's inactive knights without paying grain. Knights at home are ready already. |
| Quiet Inquiry | 3 | Choose another living player, inspect their unrevealed progress hand and optionally take one card. Revealed points cannot be picked. |
| Border Writ | 2 | Displace an opposing knight at the end of one of the player's roads without committing a knight. Its owner chooses an empty retreat site along their own roads. Leave it active if it retreats and remove it when it cannot. A knight displaced from a home retreats inactive. |
| Seizure Order | 2 | Every living opponent at or above the player's score discards half their resources and commodities, rounded down, through their own choices. Skip opponents with a zero debt. |
| Roving Levy | 2 | After the first attack, move the robber and take one random ordinary card from every eligible opposing owner bordering its new tile. Each owner contributes at most one card. |
| Pledge Levy | 2 | Select a living opponent with a knight. They choose a knight to remove. The player may recruit into a legal vacancy at or below the removed rank, within stock, inheriting the readiness that grain or Mustering Call gave it. This replacement can reach the top rank without the ordinary improvement prerequisite. |
| Civic Charter | 1 | Reveal on draw for one point. |
| Tribute Feast | 2 | Each higher-scoring opponent chooses two ordinary cards to transfer to the player, or the one card they hold. Skip empty hands. |

Seizure and Tribute handoffs depend on the public combined hand total. Keep the matching opponent's card types and surrender options private to them.

#### REQ: knights-at-home

A knight inside a settlement, city or metropolis is always ready. It costs no grain, there is no command to ready it, and an attack does not make it inactive. It adds its rank to the defence like any ready knight.

This readiness belongs to the home. A knight that enters gives up the readiness it paid for. A knight that leaves, by a move, a card or the loss of the home, is inactive. For example, ready a knight for one grain, move it into a city and let it defend against two attacks for free. When it moves out again, it needs another grain.

Only [Conquestor](https://github.com/sneat-games/hextlers-ext-conquestor) lets knights enter a home. Without it every knight stands at a corner, and the defence depends on rank and paid readiness alone, never on which corner.

A knight protects no terrain, inside a home or outside. Only buildings decide what a tile pays, where a farm stands and whom the robber takes from.

#### REQ: displaced-knights

Standard lets a ready knight [displace](https://github.com/sneat-games/hextlers-ext-standard/blob/main/spec/features/local-match/README.md#req-displace) a weaker rival knight. It moves the attacker and then calls `city_progress(s, "displaced", [owner, corner, knight])`, where `knight` is `[id, rank]`. The owner of the displaced knight decides next, in the turn of the attacker, in the phase `retreat` that Border Writ uses. No card counts as played.

Offer `["progress-retreat", corner]` for every free corner that the owner's roads reach from the lost corner, in ascending order and at any distance. Own homes and knights can lie on the way, rival pieces cannot. The corner that the attacker left is free. The knight keeps its rank and stays ready or inactive. If no corner is free, the only choice is `["progress-retreat", -1]`: the knight returns to its owner's supply. Then the attacker's turn goes on.

A player has two knights of each rank. Recruiting needs a free piece of rank one, and promoting needs a free piece of the next rank and returns the old one. A knight that went back to the supply can be recruited again.

#### REQ: defence-progress

The last three event faces each advance the attack track one step. The seventh advance resolves an attack and resets the track. The first attack introduces the robber on the desert. Each standing city or metropolis adds one threat. Ready knights contribute their rank, then become inactive after attack resolution, except [at home](#req-knights-at-home). Activation costs one grain per knight outside Mustering Call. Promotion retains readiness, can occur once per knight per turn and requires unused stock at the higher rank. Ordinary top-rank promotion requires Politics level three.

Equal or greater defence succeeds. If the unique leading contributor is positive, grant them one public defence point. If positive leaders tie, offer each one deck choice in clockwise order from the roller and apply the normal progress draw and cap rules. In a classic game the two rules for a successful defence go further than the rulebook's examples, so they are our reading of it. A tie at strength zero counts: when no city stands and no knight is ready, the island holds, nobody gets the point and every living player draws one card. There are six defence points in all. When six have been given, a sole best defender gets nothing. Earlier games keep their rules: no cards at strength zero and no limit. On defeat, each seat with the least defence among seats with vulnerable cities chooses one such city to downgrade, losing its wall. Metropolises are protected. A normal seven moves the robber after eligible ordinary discards once the first attack has happened. On an island without a desert, that enables the first move from off board. Choose one bordering opposing owner to steal from, if any. Standard starts the same robber move when a ready knight [chases the robber](https://github.com/sneat-games/hextlers-ext-standard/blob/main/spec/features/local-match/README.md#req-chase). The chosen tile produces no resources or goods until the robber moves.

#### REQ: points

Standard counts one point for a settlement, two for a city and three for a metropolis, and adds Longest Route. The provider adds one more for a metropolis in a classic game, one for each revealed point card, one for each defence point and one for control of the merchant. A seat without a home gets none of them.

#### REQ: lost-cities

A lost city becomes a settlement. In a [classic game](https://github.com/sneat-games/hextlers-ext-standard/blob/main/spec/features/local-match/README.md#req-classic) its owner needs a settlement piece for that. With all five on the board the city piece stays, lying on its side. Add its corner to the public list `lostCities`, in ascending order. The home counts as a settlement in every way: one point, settlement income, no wall and no target for the next attack. [Standard](https://github.com/sneat-games/hextlers-ext-standard/blob/main/spec/features/local-match/README.md#req-pieces) counts the piece as a city piece and offers its owner no other upgrade before this one. Its knights stay. Earlier games have no limit and no such list.

## Acceptance Criteria

### AC: points

**Given** six sets of homes, zero to two revealed cards, three counts of defence points, the merchant with the player or with a rival and both rule versions, **when** the provider adds its points, **then** Lean and Starlark agree. Prove that a metropolis is worth four points in a classic game and that a seat without a home has none.

### AC: progress-decks

Check valid and invalid permutations, all deck definitions and quantities, event die routing, clockwise draws, empty decks and recycling. Test retention and point reveal on the turn and between turns. Prove the inclusive threshold, card conservation through discard/play, revealed-point cap exclusion and no pre-roll access for other cards. Verify rejections for stale, unowned and wrong-phase choices. Test repeat plays, forced end discard and the immediate nonactive discard before production. Model and verify event, cap and timing with a semantic mutation probe.

### AC: card-effects

Exercise each card's effect in the interpreter, including impossible effects and the distinction between ordinary and progress cards. Cover duplicate card types and multiple players, cap and stock limits, forgotten expenses, blocked routes, selection boundaries, anti-stacking, hand privacy and unchanged unaffected players. Test decisions in clockwise order and exact replay of all supplied choices and random inputs.

For every card, start a legal placed match, purchase the relevant improvement and earn that card by the authority's draw or reveal. Supply the observed pre-state, command and scoped data to an independent Lean model. Compare its legal choices in order, next decision seat, effects, events and metrics with the scoped Starlark responses. Verify the resulting authority state against the modeled changes and compare full-state checkpoints in the two runners during replay. Exercise full and empty Quayside replies, wrong-time or unowned play, unavailable choices and out-of-range theft. Reject deliberate wrong-responder and discarded-iron price changes.

Complete actual placement on standard and Iron World geometry, swap distinct probability counts and verify the corresponding odds on every tile. Mutating the policy to preserve old odds must fail. Verify shared endpoints, a trapped knight without a retreat, a top-rank replacement with readiness intact and zero-debt skips. Compare eligible numbers, open endpoints and both debts with Lean.

In a classic game compare 28 merchant tiles with Lean, with and without the desert. Compare every course of a turn with two copies of Quayside Barter, one opponent with commodities, one without who may leave the game, zero to two resources and up to six decisions: 621 positions with their choices. Prove that one copy makes one offer to each opponent, that postponing keeps the offers, that returning to them plays no card, that a pass closes them, that an empty hand keeps them and that a second copy is free when nobody is left to receive one.

### AC: discounts

**Given** zero to two copies of Hoistwright or of Ward Clinic and zero to three purchases in the same turn, **when** paying, **then** Lean and Starlark agree which purchases are cheaper in classic and in earlier games. Prove that every copy serves exactly one purchase. A copy never lowers a price twice and is lost at the end of the turn.

### AC: knights-at-home

**Given** homes at levels zero through three, three ranks and both states of paid readiness, **when** an attack resolves, **then** Lean and Starlark agree on readiness before it, on strength and on readiness after it. Prove that a knight at home stays ready after an attack, that a knight outside does not, and that without knights at home the strength never depends on a corner. Refuse grain for a knight at home. Mustering Call skips it. Check the way in, the way out, a card that takes the knight out and a city with two knights that becomes a settlement.

### AC: displaced-knights

**Given** four nets of roads, among them a ring, a gap and no road at all, and four corners that each hold nothing, an own home or knight or a rival home or knight, **when** a knight is displaced beside them, **then** Lean and Starlark agree on the retreats in all 324 cases and at least one choice exists. Prove that a rival on the only way and a player without roads leave only the supply, and that a ring leads around a rival. **When** the owner chooses, **then** the knight keeps its rank and readiness, no card counts as played and the attacker's turn returns. Check the two pieces of each rank, one promotion per knight and turn, Politics level three for the third rank and readying a new recruit.

### AC: defence-progress

From a legal three-seat Iron World start, recruit, promote and pay grain to ready two knights. Compare tied defence awards and clockwise decision seats. Confirm that the first arrival on a board without a desert enables the robber off board and that a subsequent seven moves it onto the island.

For classic games compare the point and the draws of a successful defence with Lean for three seats, strengths from zero to two, threats from zero to three and zero, five or six points given. Prove that all draw when nobody has strength and that no seventh point exists. Compare the seats that lose a city with Lean for three seats with every strength from zero to two, with and without an ordinary city, against threats of three, five and six. Compare every step of the ship on each event face, before and after the first attack, the threat of three buildings at every level against each defence, readying a knight for grain and the pieces for recruits with Lean. Prove that the seventh step attacks, that a metropolis counts as one city and that readying costs one grain. Test each stage of the attack, several ranks and seats, equal defence, ties, higher threat, pre-attack robbery rejection and stopped production. Check that reward choices and final defence activation state are independent of input order. Reject a stolen card index outside its victim's ordinary hand.

### AC: lost-cities

**Given** none to five settlements and none to three cities on their side, **when** a player loses a city in a classic and in an earlier game, **then** Lean and Starlark agree on the settlement pieces and the cities on their side. Prove that a classic loss never needs a sixth settlement piece. The wall goes and the knights stay.

### AC: development

**Given** 7 current pieces, 6 targets, 2 ownership states and 2 slots, **when** all 168 are checked, **then** exactly five succeed. Prove eligibility, refusal safety and one-shot commitment in Lean. Check skipped levels, terminal pieces, enemy sites, repeat use and all five event payloads.

See the [host composition contract](https://github.com/sneat-games/hextlers/blob/c6bfe56e67f39297e779113d5cc04ad7ec7aa2a0/spec/features/rule-composition/README.md).

### AC: guilds

**Given** the desert and six productive terrain types at four base levels, **when** the production hook runs, **then** all 28 guild IDs and changes across six resources and three commodities agree with Lean. Prove that the desert has no guild and pays nothing at any level. Prove that a productive tile grants one bonus card for a city or metropolis and zero otherwise. Check that direct desert production preserves every hand while brick, iron and grain still yield their second resource. Verify mixed owners, repeated ownership, knights and metropolises at two, three and four seats. Setup pays no bonus. Check all 76 legacy income cases across 19 tiles and four base levels, including separate examples of a four-slot board with terrain and a six-slot fixture without terrain.

### AC: improvements

**Given** the three tracks and either city availability, **when** testing current levels zero through five, proposed levels zero through six and balances zero through six, **then** all 1,764 permission and result rows agree with Lean. Check all 216 unlock combinations, a changed threshold, the five-level cap, insufficient funds, replayed and malformed offers, immediate rewards and preservation on city loss. The real host must also run placed games and test turn consumption, selected modules, resources, replay and presentation.

### AC: metropolis

**Given** a target level from one to five, a holder or none, the holder's level from zero to five and a free city or none, **when** offering an improvement, **then** Lean and Starlark agree on 120 results, and the offers and permissions match them wherever a game can reach the case. Prove that level five is never taken, that level four takes nothing from a holder and that every placement needs a free city. Compare the points of eight building levels and the resources of twelve purchases, with and without the bonus cards. Play a race of three players: the first level four, a second one, the transfer at level five, a refusal without a free city, two metropolises of one player and an attack that spares them. Refuse the paid upgrade. Compare the cities that a lost attack can take from both players before and after 12 placements. Prove that the old host is open to pillage again and the new one is not. Compare bonus rewards at the end of the supply in 12 cases, and four sites that keep or lose a title.

**Given** a player who loses the last city, **when** trying to improve, **then** refuse it, keep levels, goods and abilities, and allow it again after the next city. Compare 48 cases of two homes, three levels and four balances, and prove the pause for any number of homes.

### AC: level-three

**Given** six levels, **when** quoting three rates and judging living and eliminated players who received zero to two cards, **then** Lean and Starlark agree on 18 rates and 36 choices. Resources keep their rates. Compare the order of the choosers for 24 combinations of roller and seats, 128 menus with and without iron for every set of sold-out kinds, and four runs in which each choice shrinks the supply for the next. Prove that only a due seat chooses and that no sold-out kind is offered. Check that earlier games have neither ability.

### AC: events

**Given** each pair of die faces, **when** applying the event across three tracks, six levels, living and eliminated seats and empty and occupied slots, **then** Lean and Starlark must agree on recipients in order and all final hands for 2,592 cases. Prove that recipients are alive and have space, that faces four to six grant nothing and that the red threshold is inclusive. Check each starting seat on boards of two to four players, retained levels with no city, a repeated award, an empty result following a previous award, unchanged commodities and invalid die rejection before mutation.

### AC: walls

**Given** every combination of ownership, four building levels, zero to three other walls and zero to three bricks, **when** offering, buying or losing a wall, **then** Lean and Starlark agree on 128 decisions, balances, hand limits and retention outcomes. Prove an accepted purchase raises protection by two to at most thirteen and spends exactly two bricks. Reject duplicate sites and malformed indices. Check another owner’s hand and walls remain unchanged.

## Open Questions

Placement topology, activation, resource costs, promotion frequency and scoring need M3b playtests.

---
*This document follows the https://specscore.org/feature-specification*
