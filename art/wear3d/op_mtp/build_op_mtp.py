"""Compatibility entry point for the original pilot command."""
import runpy
import sys
from pathlib import Path

if __name__ == '__main__':
    sys.argv = [sys.argv[0], '--', 'op_mtp']
    runpy.run_path(str(Path(__file__).resolve().parents[1] / 'build_outfit.py'), run_name='__main__')
