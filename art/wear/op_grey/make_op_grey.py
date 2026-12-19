import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _template import make

TOP = [(150, 153, 150), (96, 102, 105), (67, 71, 76), (41, 44, 50)]
BOTTOM = TOP

if __name__ == "__main__":
    make(__file__, TOP, BOTTOM)
