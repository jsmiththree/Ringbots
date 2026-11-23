# Ringbots design context

Local working notes split out of the design document [Our Thoughts on Ringbots](https://docs.google.com/document/d/1EBi1aE6UWebbCDr_MCTRNsiSxO9PE6tPFMGpxAtwaiY/edit) and the [shared Drive folder](https://drive.google.com/drive/folders/1UIDdYlvKWp7DTWIwFE0Uh_kvxlYP7SGA) updated alongside it. That folder holds the document plus the parts and rings spreadsheets. The document stays the source of the gameplay rules. Local copies of both spreadsheets are in [catalog/](catalog/). A sync replaces those files from Drive. These markdown files are a read-only transcription, grouped so each system can be opened on its own. How the prototype is built is a separate note in [engineering/README.md](../engineering/README.md). Figures from the source are saved in [images/](images/) and linked from the file that uses them.

## Scope

Included:

- Combat, source section 4.
- The component, team, deployment, and organized-play rules combat depends on, from the Ringbot overview and the Setting 1 match rules.

Left in the source document:

- Purpose and mission.
- Setting prose.
- The worldbuilding ideas parking lot (transhumanism, time travel).

Setting 2 combat (protect the Ringfighter, third-party interruptions) is recorded only as deferred. The source marks that win condition as later work.

## Files

| File | What it holds |
| --- | --- |
| [components.md](components.md) | The six parts, body segments, armour model, teams, deployment, match and forfeit rules |
| [stats.md](stats.md) | Base stats and which part contributes which stats |
| [actions.md](actions.md) | The eight action categories, their scopes, and quirks |
| [techniques.md](techniques.md) | Technique effects on Head and Arm actions |
| [status-conditions.md](status-conditions.md) | Status conditions and how reapplication works |
| [resolution.md](resolution.md) | Derived combat values, space, terrain, and mechanical terms |
| [combat-flow.md](combat-flow.md) | Real-time command loop, win conditions, and CPU |
| [catalog/parts.csv](catalog/parts.csv) | Named Head, Arm, and Leg parts and their sheet stats |
| [catalog/rings.csv](catalog/rings.csv) | Ring names and a number for each action category |

## Names used twice

The source uses a few words for two different things. These files keep both meanings and name which one is in play.

- **Attribute** is a part stat (`ATT`, pair-ring compatibility) and also the name of an action category (Strike, Berserk, Shoot, and the rest).
- **Scope** is the action-category width (Standard, Wide, Narrow, Unrestricted) and also a derived value (`SCP`) for how forgiving target selection is.

## Unresolved in the source

These are transcribed as written. No formulas or missing stats were filled in.

- Derived values name their inputs, and each one has an example function. The source leaves the exact form, scaling, and units to the engineer, and it measures durations in time rather than frames. The Critical Hit example is the same exported image as Dampening, while the prose sets those thresholds apart: under 100% for Dampening, and 200% or more for a Critical Hit.
- Parts each contribute stats, and resolution reads user-level stats such as Power and Rate of Success. How a bot combines the same stat from several parts is not defined.
- Action scopes have no angles or distances. "Specified factor" on techniques, on Clash, and on Braced has no number.
- The terrain grid marks performance with ++, +, or -. Those marks are not defined. Tank is described as unaffected by terrain, and its row is - in every column.
- Parry is defined as a term and referenced by Defend and Bind. It has no full timing or input spec.
- The deployment distance still has no number. The starting layout is the figure in [components.md](components.md).
- CPU behavior is a weighted decision tree and is planned last. Six individual incentives are listed, and the last one is an unfinished sentence. The team-level list is empty. No weights are written.
- Representative robot segments are named in [components.md](components.md). The source does not say how they connect, which component owns which segment, or how a segment moves.
