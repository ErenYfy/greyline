from pathlib import Path
import runpy

builder = Path(__file__).resolve().parents[2] / 'weapons/vk47_bastion/build_vk47_bastion.py'
runpy.run_path(str(builder), init_globals={'item': 'stock_vk_wood'})
