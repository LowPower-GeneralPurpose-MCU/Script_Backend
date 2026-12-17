import sys
from pathlib import Path

# Asap7/Script vao sys.path de "import iolib" chay ca khi pytest goi tu noi khac.
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
