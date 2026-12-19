import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _uniform import existing, save, solid

TOP = (78, 88, 63)

if __name__ == "__main__":
    shirt = solid("op_combat", TOP, "olive", sleeves=existing("op_olive", "shirt"))
    save(__file__, shirt, existing("op_olive", "pants"))
