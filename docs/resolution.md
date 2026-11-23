# Combat resolution

Source: the combat function list, field of view, cross-crush, leg types, and the mechanical glossary. Inputs are what the source names. Each output has an example function. The source says those examples show the intended relationships between inputs, and that their exact form, scaling, and units are left to the engineer. Durations are measured in time rather than frames, so they do not depend on the frame rate.

"User" is the Ringbot the value is about, unless an input says Source or Target. Those labels are kept as printed, including where the same idea is worded differently on neighboring rows.

The Critical Hit example and the Dampening example are the same exported image. The prose defines the two thresholds differently.

## Timing

Combat time is real, except when a player Ringbot is waiting for an order. The command loop is in [combat-flow.md](combat-flow.md).

| Output | Abbr. | Meaning | Inputs | Example |
| --- | --- | --- | --- | --- |
| Boot Time | BTT | Time to reach Neutral at the start of combat. | User's RAM, user's Propulsion. | ![Boot Time example](images/example-boot-time.png) |
| Action Start-up | STU | Time to perform an action, measured from Neutral. | User's RAM, user's Charge. | ![Action Start-up example](images/example-startup.png) |
| Action Duration | ADR | How long the action is active. | User's Active. | ![Action Duration example](images/example-duration.png) |
| Action Wind-down | WND | Time to return to Neutral after the action. | User's RAM, user's Radiation. | ![Action Wind-down example](images/example-wind-down.png) |

The worked example in the source runs an action as start-up, then active time, then wind-down (`STU`, then `ADR`, then `WND`), unless something interrupts it.

| Output | Abbr. | Meaning | Inputs | Example |
| --- | --- | --- | --- | --- |
| Hitstun | HST | How long a hit keeps the target from returning to Neutral. | User's Start-up, user's Wind-down. | ![Hitstun example](images/example-hitstun.png) |
| Hitstop | HTS | How long combat freezes to emphasize the impact. It increases relative to the Damage dealt. | User's Damage. | ![Hitstop example](images/example-hitstop.png) |

## Damage

| Output | Abbr. | Meaning | Inputs | Example |
| --- | --- | --- | --- | --- |
| Damage | DMG | Damage dealt to parts that were hit. | User's Power, user's Affinity, user's Proximity or Remoteness, user's RAM, user's Intent, target's Defence. | ![Damage example](images/example-damage.png) |
| Intent | INT | Percent scalar on damage. | User's Rate of Success, user's Affinity, user's Proximity or Remoteness, user's Centering, target's Evasion. | ![Intent example](images/example-intent.png) |
| Dampening | DMP | True when the incoming action's Intent is under 100%. | Source's Intent. | ![Dampening example](images/example-intent-compare.png) |
| Critical Hit | CRT | True when the action's Intent is 200% or more. | User's Intent. | ![Critical Hit example](images/example-intent-compare.png) |
| Cross-Crush | CRC | Extra damage scalar from the target's pushback trajectory. It increases as the incoming attack approaches a head-on angle against that trajectory. | Target's Pushback Distance, target's Pushback Rate, the angle between the target's pushback trajectory and the incoming attack. | ![Cross-Crush example](images/example-cross-crush.png) |

Proximity is the Grapple input. Remoteness is the Ranged input.

When Dampening is true, the incoming damage is redirected to whichever non-Head part has the most Armour left.

On a Critical Hit, excess incoming damage overflows into other parts, prioritizing non-Head parts with the most Armour left.

Drone sets the action's Intent to 200%. Missile sets it to 100%. Both are techniques, and both make the projectile ignore allies on its path.

## Space and facing

Each Ringbot has a field of view. The centerline points straight ahead. The radius is Reach for a Grapple action and Range for a Ranged action. The width of the periphery comes from the action's Scope.

![Field of view: a forward cone with a centerline, rooted at the Ringbot.](images/field-of-view.png)

| Output | Abbr. | Meaning | Inputs | Example |
| --- | --- | --- | --- | --- |
| Scope | SCP | How far off the facing direction a target can still be selected. | User's Attribute. | ![Scope example](images/example-scope.png) |
| Centering | CTR | Angle from the target to the centerline of the action's Scope, as a percentage. | User's Scope, target's position. | ![Centering example](images/example-centering.png) |
| Size | SIZ | Space the Ringbot occupies. | User's RAM. | ![Size example](images/example-size.png) |

The Scope *value* is this derived tolerance. The Scope *class* on an action (Standard, Wide, Narrow, Unrestricted) is defined in [actions.md](actions.md).

| Output | Abbr. | Meaning | Inputs | Example |
| --- | --- | --- | --- | --- |
| Pushback Distance | PBD | How far damage pushes the target backward. | Source's Damage, user's RAM, user's total Armour. | ![Pushback Distance example](images/example-pushback-distance.png) |
| Pushback Rate | PBR | How fast that push moves the target. | Source's Damage, user's RAM, user's total Armour. | ![Pushback Rate example](images/example-pushback-rate.png) |
| Poise | POI | Resistance to being interrupted by an opponent's attack. | Source's Damage, user's RAM, user's total Armour. | ![Poise example](images/example-poise.png) |
| Travel | TRV | The rate at which a Ringbot may move in a single action. | User's Type, user's Propulsion, user's RAM. | ![Travel example](images/example-travel.png) |
| Torque | TRQ | The rate at which the Ringbot can rotate along its centerpoint. | User's RAM, user's Propulsion. | ![Torque example](images/example-torque.png) |

Cross-Crush applies when the target is already in pushback and that pushback trajectory points toward the Ringbot that is hitting it. In the source figures the bottom Ringbot hits the middle one and pushes it upward, while a second hit comes from the top Ringbot at a downward angle. Potency increases from the first figure to the third. No angles are given.

![Lowest Cross-Crush: the upper hit comes in at a shallow angle to the upward push.](images/cross-crush-1.png)

![Higher Cross-Crush: the upper hit is steeper.](images/cross-crush-2.png)

![Highest Cross-Crush: the upper hit is in line with the upward push.](images/cross-crush-3.png)

## Terrain

Leg Type is the leg set's Type stat. It changes how well movement actions work on a terrain.

| Leg type | Best terrain |
| --- | --- |
| Air | Plains and desert. |
| Multi-legged | Rocky and valley. |
| Two-legged | Grasslands and forest. |
| Wheels | City and interior. |
| Sea | Shore and underwater. |
| Float | Performs well everywhere. |
| Tank | Unaffected by terrain. |

The source also prints a grid. `++` is on a leg type's best terrains. `+` is on every terrain for Float. `-` fills the other cells, including every cell for Tank.

| Leg type | Plains | Desert | Rocky | Valley | Grasslands | Forest | City | Interior | Shore | Underwater |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Air | ++ | ++ | - | - | - | - | - | - | - | - |
| Multi-legged | - | - | ++ | ++ | - | - | - | - | - | - |
| Two-legged | - | - | - | - | ++ | ++ | - | - | - | - |
| Wheels | - | - | - | - | - | - | ++ | ++ | - | - |
| Sea | - | - | - | - | - | - | - | - | ++ | ++ |
| Float | + | + | + | + | + | + | + | + | + | + |
| Tank | - | - | - | - | - | - | - | - | - | - |

## Terms

| Term | Meaning |
| --- | --- |
| Neutral | The state in which a Ringbot can take orders. |
| Parry | Cancels an incoming Strike, Berserk, Shoot, or Aim Shot. If it triggers, the user returns to Neutral immediately. |
| Clash | Attacks can clash, reducing Radiation by a specified factor for the rest of that action. A Clash occurs when two or more opposing attacks collide within their ADR state. |
| Quirk | Extra effect from the action category. |
| Technique | Extra effect from the specific action. |
| Status condition | See [status-conditions.md](status-conditions.md). One of each at a time; a new application of the same status replaces the old one. |
