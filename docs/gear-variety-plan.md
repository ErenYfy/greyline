# Gear variety plan

Owner direction (20 Dec 2026): "we need different looking ones for every kind of armor not the same ones different color".
Rule: every item in a family has its own silhouette. Colour variants share a base mesh and need no new model (only textures if the colour differs). All rebuilds use the clean real-world finish (no wear). Keep the 8 checks and rig rules (vest/carrier panels 86-90% of torso width, side closures to +-1.057 studs).

## Helmets (one distinct shape per type)
| Item | Action | Shape |
|---|---|---|
| helmet_ballistic | keep (base) | high-cut ballistic |
| helmet_hc1, helmet_bulwark, helmet_arc3 | colour variants of helmet_ballistic | tan / coyote / ranger green (ballistic = olive) |
| helmet_ridge6 | REBUILD | mid-cut ACH-style, covers the ears, cloth cover + elastic band, no rails |
| helmet_ridge6_mandible | REBUILD | ridge6 + mandible guard |
| helmet_steelpot | keep | classic steel pot |
| helmet_pasgt | NEW | PASGT-style kevlar: deep, front brim lip, covers ears + nape, woodland cover |
| helmet_sphere | NEW | Russian-style deep round steel sphere, low over ears and nape |
| helmet_anvil | keep | full-face assault |
| helmet_hc4_shield | REBUILD | heavy mid-cut with big flip-up armoured face shield hinged at the temples |
| helmet_visor | colour variant of helmet_hc4_shield | black |
| helmet_picket | keep | riot |
| helmet_tidewater | REBUILD | real bump helmet: thin skate-like shell, big vent slots, rails |
| helmet_ventline | colour variant of helmet_tidewater | black |
| helmet_halo_visor | REBUILD | ballistic mask helmet: rounded shell + one-piece dark visor over the whole face |
| helmet_cap | keep | cap |
| helmet_fieldcap | REBUILD | boonie hat: wide soft brim, chin cord |
| helmet_beanie | NEW | knit watch cap |

## Armor / carriers (one distinct shape per item)
| Item | Action | Shape |
|---|---|---|
| vest_soft | adjust | concealable soft vest: smooth, thin, wraps torso, velcro side straps, no pouches |
| armor_pi4 | REBUILD | patrol outer vest: soft vest + front/back pocket panels, radio pouch, ID panel "PATROL" (fictional) |
| vest_plate | adjust | slick plate carrier: plate bags + cummerbund only |
| armor_beat2 | REBUILD | flak jacket: thick quilted full-coverage vest, stand-up collar, zip front, big bottom pockets |
| vest_heavy | keep | |
| carrier_rook | keep | 6-mag front flap |
| carrier_breacher | REBUILD | big front admin/breaching pouch + side plates + groin flap |
| carrier_hold6 | REBUILD | full-coverage Russian-style wraparound armour vest, collar, lower-back skirt |
| carrier_trench5 | REBUILD | integrated split-front chest rig (zip seam down the middle, mags in two columns) |
| carrier_phalanx | REBUILD | tall coverage: smooth front plate bag + side plates + kidney flaps, hydration tube over shoulder |
| carrier_patrolman | REBUILD | soft vest + two big cargo pockets, radio on the shoulder |
| carrier_lpv2 | keep | smooth front with kangaroo pouch, no external mags |
| carrier_drift3 | REBUILD | asymmetric: radio pouch high left, dump pouch low right, med pouch centre, hydration back panel |
| carrier_lowline4 | REBUILD | minimal: single front plate on an H-harness |

Remaining queued runs (7-16) follow the same rule: no two items in a family share a silhouette.

## Run split
1. V1 + V2 in parallel (helmets): V1 = ridge6, ridge6_mandible, pasgt, sphere (owns gearkit_helmet.py). V2 = hc4_shield, tidewater, halo_visor, fieldcap, beanie (imports gearkit_helmet, owns new gearkit_helmet2.py). Then helmet contact sheet.
2. V3 + V4 in parallel (armor): V3 = vest_soft, vest_plate, armor_pi4, armor_beat2, carrier_patrolman (owns gearkit_armor.py). V4 = carrier_breacher, carrier_hold6, carrier_trench5 (owns gearkit_carrier.py).
3. V5 = carrier_phalanx, carrier_drift3, carrier_lowline4 (imports, owns gearkit_carrier2.py), alongside the gun factory-finish pass.
