import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _template import make

if __name__ == "__main__":
    make(__file__, (151, 83, 44), (75, 70, 59))
