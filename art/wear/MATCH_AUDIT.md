# Shirt fabric audit before fixes

The sleeve column checks the tile against the whole shirt. All 11 tiles match the arms, and all cuff and glove colours match the generated values.

| Outfit | 2D shirt OK? | Sleeve tile OK? | 3D OK? | Finding |
|---|---|---|---|---|
| op_mtp | Yes | Yes | Yes | MTP throughout |
| op_mtp_combat | No | Arms only | No | Black classic torso and UpperTorso conflict with MTP arms and tile |
| op_woodland | Yes | Yes | Yes | Woodland throughout |
| op_flecktarn | Yes | Yes | Yes | Flecktarn throughout |
| op_digital_flora | Yes | Yes | Yes | Digital flora throughout |
| op_desert_tan | Yes | Yes | No | LowerTorso uses MTP trousers instead of tan shirt fabric |
| op_ranger_green | Yes | Yes | No | LowerTorso uses khaki trousers instead of ranger green |
| op_black | Yes | Yes | Yes | Black throughout |
| drifter_workwear | Yes | Yes | N/A | Ochre with reflective trim across body and arms |
| drifter_hoodie | Yes | Yes | N/A | Woodland throughout |
| drifter_tracksuit | Yes | Yes | N/A | Navy with matching red and cream trim across body and arms |
