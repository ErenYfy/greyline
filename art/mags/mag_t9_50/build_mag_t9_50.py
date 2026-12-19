from pathlib import Path
import runpy
runpy.run_path(str(Path(__file__).resolve().parents[2]/'weapons/t9_hornet/build_t9_hornet.py'),init_globals={'target':__file__})
