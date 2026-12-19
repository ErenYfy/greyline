import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _template import make

TOP = [(166, 106, 57)]
BOTTOM = [(130, 117, 95), (89, 77, 65), (65, 61, 54), (43, 41, 36)]

if __name__ == "__main__":
    make(__file__, TOP, BOTTOM)
