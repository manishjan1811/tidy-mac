"""Compatibility entry point for the original Blender command."""
from pathlib import Path
from runpy import run_path
run_path(str(Path(__file__).with_name("poses.py")))
