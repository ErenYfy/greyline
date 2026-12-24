"""Small things that lie about and can be kicked, shot and blown away. Their
weight is in shared/Map/Loose.luau. They don't block anybody."""
from kit import box, curve, lathe, rod, rot, tube
from props import CHROME, GREY, WHITE, prop


@prop("soda_bottle", "none")
def soda_bottle(p):  # orange lemonade in clear glass, with a waist
    p.add("glass", (232, 138, 62), lathe([(0, 0), (0.115, 0), (0.125, 0.04), (0.125, 0.2), (0.1, 0.3), (0.122, 0.44), (0.1, 0.56), (0.05, 0.7), (0.045, 0.8), (0, 0.8)], 14), clear=0.35)
    p.add("plastic", (232, 122, 40), lathe([(0, 0.02), (0.1, 0.02), (0.11, 0.2), (0.088, 0.3), (0.105, 0.42), (0, 0.42)], 12))
    p.add("card", (44, 112, 150), lathe([(0.128, 0.05), (0.128, 0.19)], 14))
    p.add("paint", (214, 60, 44), rod((0, 0, 0.78), (0, 0, 0.83), 0.055, 10))


@prop("water_bottle", "none")
def water_bottle(p):
    p.add("plastic", (176, 200, 212), lathe([(0, 0.02), (0.13, 0), (0.15, 0.04), (0.14, 0.3), (0.15, 0.34), (0.15, 0.78), (0.06, 0.98), (0.05, 1.05), (0, 1.05)], 14), clear=0.45)
    p.add("plastic", (52, 96, 152), lathe([(0.154, 0.42), (0.154, 0.68)], 14), rod((0, 0, 1.03), (0, 0, 1.11), 0.065, 12))


@prop("tin_can", "none")
def tin_can(p):  # opened and eaten empty, the lid bent up
    p.add("steel", CHROME, lathe([(0, 0), (0.15, 0), (0.155, 0.02), (0.145, 0.04), (0.145, 0.38), (0.155, 0.4), (0.135, 0.4), (0.13, 0.04), (0, 0.03)], 16))
    p.add("steel", CHROME, rod((0, 0.14, 0.4), (0, 0.17, 0.68), 0.01, 4), box((0.24, 0.015, 0.26), (0, 0.16, 0.54), rot(x=-8), r=0.005))
    p.add("card", (150, 62, 44), lathe([(0.149, 0.07), (0.149, 0.35)], 16))


@prop("small_box", "none")
def small_box(p):
    p.add("card", (178, 142, 98), box((1.05, 0.8, 0.62), (0, 0, 0.31), r=0.015))
    p.add("card", (204, 176, 132), box((1.06, 0.16, 0.01), (0, 0, 0.625), r=0), box((0.01, 0.16, 0.2), (0.53, 0, 0.53), r=0), box((0.01, 0.16, 0.2), (-0.53, 0, 0.53), r=0))
    p.add("card", WHITE, box((0.34, 0.01, 0.24), (0.2, -0.404, 0.34), r=0))


@prop("bucket", "none")
def bucket(p):
    p.add("plastic", (54, 78, 104), lathe([(0, 0), (0.38, 0), (0.5, 0.92), (0.54, 0.92), (0.54, 0.98), (0.47, 0.98), (0.36, 0.05), (0, 0.04)], 20))
    p.add("steel", GREY, tube(curve([(-0.52, 0, 0.9), (-0.42, -0.32, 0.72), (0, -0.52, 0.62), (0.42, -0.32, 0.72), (0.52, 0, 0.9)], 5), 0.018, 6))
