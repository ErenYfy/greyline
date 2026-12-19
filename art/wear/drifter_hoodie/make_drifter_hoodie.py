import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _template import make

TOP = [(130, 114, 82), (70, 69, 52), (92, 73, 54), (41, 40, 33)]
BOTTOM = [(64, 89, 116)]

if __name__ == "__main__":
    make(__file__, TOP, BOTTOM)
