import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _template import make

TOP = [(210, 184, 138), (179, 153, 105), (148, 109, 77), (133, 132, 92)]
BOTTOM = TOP

if __name__ == "__main__":
    make(__file__, TOP, BOTTOM)
