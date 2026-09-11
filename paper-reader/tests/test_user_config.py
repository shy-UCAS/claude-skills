import importlib.util
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('paper_reader_config', Path(__file__).resolve().parents[1] / 'user_config.py')
config = importlib.util.module_from_spec(spec)
spec.loader.exec_module(config)


class ProjectConfigTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_missing_config_discovery_does_not_write(self):
        result = config.discover(self.root)
        self.assertEqual(result['status'], 'needs_selection')
        self.assertEqual(list(self.root.iterdir()), [])

    def test_existing_notes_are_preferred(self):
        (self.root / 'PaperNotes').mkdir()
        self.assertEqual(config.discover(self.root)['status'], 'reuse_existing')

    def test_ambiguous_directories_require_selection(self):
        (self.root / 'PaperNotes').mkdir()
        (self.root / 'notes').mkdir()
        self.assertEqual(config.discover(self.root)['status'], 'needs_selection')

    def test_relocation_and_ancestor_discovery(self):
        original = self.root / 'original'
        original.mkdir()
        config.initialize(original, 'PaperNotes')
        moved = self.root / 'moved'
        shutil.move(original, moved)
        child = moved / 'nested'
        child.mkdir()
        with patch.dict('os.environ', {}, clear=True), patch.object(Path, 'cwd', return_value=child):
            result = config.load_config()
        self.assertEqual(result['resolved_notes'], moved / 'PaperNotes')
        self.assertFalse(result['zotero_enabled'])
        self.assertFalse(result['obsidian_enabled'])

    def test_missing_old_path_is_not_recreated(self):
        config.initialize(self.root, 'PaperNotes')
        (self.root / 'PaperNotes').rmdir()
        self.assertEqual(config.discover(self.root)['status'], 'needs_selection')
        self.assertFalse((self.root / 'PaperNotes').exists())

    def test_init_preserves_existing_config(self):
        path = config.initialize(self.root, 'PaperNotes')
        original = path.read_bytes()
        with self.assertRaises(config.ConfigError):
            config.initialize(self.root, 'other')
        self.assertEqual(path.read_bytes(), original)

    def test_legacy_project_vault_is_detected(self):
        (self.root / 'papers').mkdir()
        (self.root / 'user-config.json').write_text(json.dumps({'vault_path': '.', 'paper_notes_folder': 'papers'}))
        result = config.discover(self.root)
        self.assertEqual(result['status'], 'reuse_existing')
        self.assertEqual(result['candidates'][0]['path'], str(self.root / 'papers'))

    def test_disabled_zotero_is_explicit(self):
        config.initialize(self.root, 'PaperNotes')
        with patch.dict('os.environ', {'PAPER_READER_PROJECT': str(self.root)}):
            with self.assertRaisesRegex(config.ConfigError, 'Zotero is disabled'):
                config.zotero_db_path()

    def test_utf16_config(self):
        path = config.initialize(self.root, 'PaperNotes')
        text = path.read_text(encoding='utf-8')
        path.write_text(text, encoding='utf-16')
        self.assertEqual(config.load_config(self.root)['resolved_notes'], self.root / 'PaperNotes')


if __name__ == '__main__':
    unittest.main()
