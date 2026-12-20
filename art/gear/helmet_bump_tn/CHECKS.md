# Strake Bump Helmet (Tan) fit and export

Pass 4, Blender 5.3.1, neutral pose. Measurements use FBX readback in Head space at 280 mm per stud. The build checks width, rise, rear drop and brow clearance against pass 3 to three decimal places.

| Measurement | Studs |
|---|---:|
| Width across clamp hardware | 1.522 |
| Shell width | 1.379 |
| Rail lips beyond maximum shell width per side | 0.054 |
| Outermost hardware beyond shell per side | 0.072 |
| Crown above head top | 0.249 |
| Centre rear rim below head top | 0.350 |
| Lowest brim over brows above Head centre | 0.121 |
| Preview brow centre above Head centre | 0.079 |
| Brim clearance above brow top | 0.032 |

The fit proxy is a 336 mm cube with a 72 mm radius on all edges and corners. Each triangle clears a supporting plane of this rounded box, using the centroid direction from its inner cube or an axis-aligned plane. Zero head intersections. Minimum guaranteed clearance is 1.167 mm at the buckle and 3.74 mm for the shell. The lowest hardware sits 6 mm above the torso top. These checks cover the rounded stand-in in a neutral pose only.

Five Head meshes, 8,784 triangles total. Head_Rails is largest at 2,384. FBX readback verified vertex positions, identity transforms and one UV set per mesh. Zero UV overlaps. Four shared 1024 x 1024 PBR maps. All five renders share the same lights and exposure.
