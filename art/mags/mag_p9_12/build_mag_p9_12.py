from pathlib import Path
import runpy
runpy.run_path(str(Path(__file__).resolve().parents[2]/'weapons/p9c_ember/build_p9c_ember.py'),init_globals={'target':__file__})
