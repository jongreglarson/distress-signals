"""Loads .env and runs dbt with the correct environment variables."""
import os
import subprocess
import sys
from pathlib import Path
from dotenv import load_dotenv

load_dotenv(Path(__file__).parent / ".env")

venv_dbt = Path(__file__).parent / ".venv" / "Scripts" / "dbt.exe"
dbt_cmd = str(venv_dbt) if venv_dbt.exists() else "dbt"

args = sys.argv[1:] or ["build"]
result = subprocess.run(
    [dbt_cmd] + args,
    cwd=Path(__file__).parent / "dbt_distress",
    env=os.environ,
)
sys.exit(result.returncode)
