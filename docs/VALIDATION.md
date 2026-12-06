# Rank and damage estimate regression — 0.4.2

The reported spellbook tooltip is Shadow Word: Death rank 2, ID 1309633, with
499–527 damage and a 102-mana cost. The action overlay showed 420 and 4.12.
The user's in-client `GetActionInfo` dump confirms the affected X action returns
`"spell", 1309633, "spell"`. It is not an old rank in the action slot.

SpellStats formats an amount as the estimated noncritical median. The unadorned
4.12 is consistent with damage per mana (420 / 102), not mana percentage, which
always includes `%`. The two rows remain configurable. Native spellbook and
action tooltip text is owned by the client; SpellStats draws the numeric overlays.

## Source findings

- The existing model omitted priest damage talents and active Shadowform.
  Darkness contributes 2/4/6/8/10%; active Shadowform contributes 10%.
  Knowing the Shadowform spell alone does not establish that the form is active.
- Twin Disciplines contributes 1–5% according to the actual spell class masks.
  Its direct mask includes SW:Death's word-1 bit `0x2`; its periodic mask
  includes SW:Pain, Devouring Plague and Mind Flay. Void Plague is excluded.
  Eligibility is not inferred from the wording “instant cast spells.”
- Rank resolution already uses the current action slot and its current spell
  override. No name-based highest-rank lookup or rank promotion is added.
- Learning now also handles `LEARNED_SPELL_IN_SKILL_LINE`. Slot, macro and icon
  changes invalidate estimates, including cached costs or unavailable results.
  Spell data readiness queues resolution even if its ID was not previously cached.

Sources:

- [Forever 1.60.1.71037 priest spell export](https://github.com/wowsims/gamedata/tree/0c2b3f0dff123ea052afd3dbef43c1490907d419/spells/priest)
- [Client-derived spell class masks and effects](https://github.com/wowsims/forever/blob/22ba5eca06ba19c1c66a24d5f30ccbd2ef2530af/sim/core/spelldata/spells_auto_gen.go)
- [Talent nodes and rank values, Forever 1.60.1.70938](https://zephras.com/data/forever/enUS/talents/1.60.1.70938.json)
- [Forever 1.60.1.71309 API/UI snapshot](https://github.com/Gethe/wow-ui-source/tree/e52e9b10ac9a55e7e3a7956f407da0872bf8a922):
  `SpellBookDocumentation.lua` learning event;
  `SpellDocumentation.lua` overrides and data readiness;
  `SharedTraitsDocumentation.lua` definition spell IDs;
  `SecretPredicateAPIDocumentation.lua` and `UnitAuraDocumentation.lua` aura access;
  `Blizzard_ActionBar/Shared/ActionButton.lua` current action and native tooltip ownership.

## Executed regression coverage

Run Lua 5.1.4 from the repository root, or from the extracted release ZIP with
absolute paths to the test scripts:

```sh
lua tests/model.lua
lua tests/bars.lua
lua tests/settings.lua
```

The model suite checks all 619 shipped ranks. Every supported priest Shadow rank
is exercised with all five Darkness/Twin Disciplines ranks, form state, unchanged
cost and timing, leech healing, and invalid/unreadable talent definitions.

The bars suite executes registered handlers through the real model and both bar
providers. It covers rank learning; committed and staged talents; active config
and talent group changes; entering/leaving Shadowform; restricted aura state and
recovery; explicit lower-rank slots; replacing and rebinding actions; macro
changes; replacing a spell with an item; and asynchronous metadata recovery.
It asserts reused FontStrings and no scheduled idle work.

One constructed fixture starts with an unmodified 420 median and 102-mana cost.
5/5 Darkness, active Shadowform and 1/5 Twin Disciplines produce 513.282 damage,
displayed as 513 and 5.03 DPM. The new regression fails on upstream 8c69f31 at
this assertion. This demonstrates the missing-modifier defect; the fixture's
spell power is synthetic and is not a measurement of the user's character.

PR CI builds the installable ZIP, extracts it, parses all Lua and runs these
three suites against the extracted addon. The existing tag workflow repeats
those checks before publishing the same archive to GitHub and CurseForge.

These are source checks and offline Lua execution. No cloud test establishes
in-client rendering, protected-action/taint behavior or native event timing.
The user's screenshots and action-ID dump are the in-client evidence supplied
for this report; the fixed addon has not yet been observed in that client.
