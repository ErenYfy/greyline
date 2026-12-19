import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _template import make

TOP = [(38, 51, 67)]
BOTTOM = [(121, 124, 103), (70, 78, 70), (89, 84, 66), (40, 46, 41)]

if __name__ == "__main__":
    make(__file__, TOP, BOTTOM)
