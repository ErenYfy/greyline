import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet2 import build

build(__file__, '464E38', 1, (1000,2000), 'Hollowmere Fieldcap', 'woodland cotton with a stitched boonie brim, foliage loops and chin cord')
