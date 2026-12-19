import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _template import make

TOP = [(129, 128, 80), (57, 72, 50), (112, 80, 55), (33, 36, 29)]
BOTTOM = TOP

if __name__ == "__main__":
    make(__file__, TOP, BOTTOM)
