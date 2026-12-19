import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _template import make

if __name__ == "__main__":
    make(__file__, (70, 72, 74), (46, 47, 50), (150, 108, 80))
