from email.parser import Parser
from pathlib import Path
import subprocess
import sys


def test_package_description_contains_readme(tmp_path):
    root = Path(__file__).resolve().parents[1]
    subprocess.run(
        [sys.executable, 'setup.py', 'egg_info', '--egg-base', str(tmp_path)],
        cwd=str(root), check=True,
    )
    metadata = Parser().parsestr((tmp_path / 'amazon_kclpy.egg-info' / 'PKG-INFO').read_text(encoding='utf-8'))
    assert metadata['Description-Content-Type'] == 'text/markdown'
    assert metadata.get_payload().strip() == (root / 'README.md').read_text(encoding='utf-8').strip()
