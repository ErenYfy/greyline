# Eldmark AC Helmet

Neutral Head fit at 280 mm per stud. The proxy is a 336 mm cube with 72 mm edge radii.

| Measurement | mm | Studs |
|---|---:|---:|
| Overall width including binding | 430 | 1.536 |
| Shell width across ears | 424 | 1.514 |
| Overall height with harness | 404.97 | 1.446 |
| Overall depth with plate | 465 | 1.661 |
| Shell crown above head | 68.98 | 0.246 |
| Top of webbing above head | 74.98 | 0.268 |
| Rear centre binding below head top | 129 | 0.461 |
| Front binding above brows | 12 | 0.043 |
| Lowest plate edge above brow level | 11 | 0.039 |
| Minimum head clearance | ~2.085 | 0.00745 |

Zero head intersections. Each triangle has a positive separating distance from the rounded proxy. A refined check on the exported shell bounded the minimum between 2.0849 and 2.0861 mm by measuring triangle distance to the 192 mm inner cube and subtracting the rounding radius. The full cut extends lower at the rear than a high cut.

| Mesh | Triangles |
|---|---:|
| Head_Shell | 3456 |
| Head_Trim | 768 |
| Head_Elastic | 1152 |
| Head_Fittings | 1440 |
| Head_Webbing | 704 |
| Head_Plate | 952 |
| Head_Harness | 992 |
| **Total** | **9464** |

Identity local transforms checked in the exchange file. One UV set per mesh. Zero overlaps across the shared atlas after readback, using bounding boxes followed by six separating axes per candidate triangle pair. Four 1024 x 1024 maps. All five views share studio lighting and exposure.
