"""Project-local paper-reader configuration; importing this module has no side effects."""
from pathlib import Path
import argparse
import atexit
import json
import os
import shutil
import sys
import tempfile

CONFIG = Path('.paper-reader/user-config.json')
DEFAULTS = {
    'schema_version': 1, 'vault_path': '.', 'paper_notes_folder': 'PaperNotes',
    'concepts_folder': 'Concepts', 'obsidian_enabled': False,
    'concepts_enabled': False, 'zotero_enabled': False,
    'zotero_db_path': '', 'zotero_storage_path': '',
    'auto_refresh_indexes': False, 'git_commit_enabled': False,
    'git_push_enabled': False,
}


class ConfigError(ValueError):
    pass


def project_root(start=None):
    explicit = start or os.environ.get('PAPER_READER_PROJECT')
    root = Path(explicit or Path.cwd()).expanduser().resolve()
    if not root.is_dir():
        raise ConfigError(f'Project directory does not exist: {root}')
    if explicit:
        return root
    for candidate in (root, *root.parents):
        if (candidate / CONFIG).is_file():
            return candidate
        if (candidate / '.git').exists():
            return candidate
    return root


def read_json(path):
    for encoding in ('utf-8-sig', 'utf-16', 'gb18030'):
        try:
            value = json.loads(path.read_text(encoding=encoding))
            if not isinstance(value, dict):
                raise ConfigError(f'Configuration must be a JSON object: {path}')
            return value
        except UnicodeError:
            continue
        except json.JSONDecodeError:
            continue
    raise ConfigError(f'Cannot decode or parse configuration: {path}')


def resolve_path(value, root):
    if not isinstance(value, str) or not value.strip():
        raise ConfigError('A nonempty directory path is required')
    path = Path(value).expanduser()
    return (path if path.is_absolute() else root / path).resolve()


def load_config(start=None):
    root = project_root(start)
    path = root / CONFIG
    if not path.is_file():
        raise ConfigError(f'Project configuration missing: {path}. Run user_config.py discover and choose a notes directory before init.')
    config = {**DEFAULTS, **read_json(path)}
    for key, default in DEFAULTS.items():
        if isinstance(default, bool) and not isinstance(config[key], bool):
            raise ConfigError(f'{key} must be a JSON boolean')
    vault = resolve_path(config['vault_path'], root)
    notes = resolve_path(config['paper_notes_folder'], vault)
    if not vault.is_dir() or not notes.is_dir():
        raise ConfigError(f'Configured directory is unavailable: {vault} / {notes}. Select an existing local directory; do not recreate an old machine path automatically.')
    config.update(project_root=root, config_path=path, resolved_vault=vault, resolved_notes=notes)
    return config


def discover(start=None):
    root = project_root(start)
    if (root / CONFIG).exists():
        try:
            config = load_config(root)
            return {'status': 'configured', 'project': str(root), 'config': str(root / CONFIG), 'notes_dir': str(config['resolved_notes'])}
        except ConfigError as error:
            return {'status': 'needs_selection', 'project': str(root), 'error': str(error), 'candidates': [], 'recommendation': str(root / 'PaperNotes')}
    candidates = []
    def add(path, reason):
        if path.is_dir() and not any(item['path'] == str(path.resolve()) for item in candidates):
            candidates.append({'path': str(path.resolve()), 'reason': reason})
    # Only inspect legacy settings inside this project, never global skills or drives.
    legacy = root / 'user-config.json'
    if legacy.is_file():
        config = read_json(legacy)
        if config.get('vault_path'):
            vault = resolve_path(config['vault_path'], root)
            notes = resolve_path(config.get('paper_notes_folder', '.'), vault)
            add(notes if notes.is_dir() else vault, 'project legacy vault_path')
    if (root / '.obsidian').is_dir():
        add(root, 'existing project vault; Obsidian is not required')
    for name in ('PaperNotes', 'paper_notes', 'notes', '论文笔记', '阅读笔记', 'vault'):
        add(root / name, 'existing notes directory')
    if not candidates and any(root.glob('*.pdf')):
        add(root, 'current project already contains papers')
    return {'status': 'reuse_existing' if len(candidates) == 1 else 'needs_selection',
            'project': str(root), 'config': str(root / CONFIG), 'candidates': candidates,
            'recommendation': candidates[0]['path'] if candidates else str(root / 'PaperNotes')}


def initialize(start, notes_dir):
    root = project_root(start)
    target = root / CONFIG
    if target.exists():
        raise ConfigError(f'Configuration already exists; edit it explicitly instead of replacing: {target}')
    notes = resolve_path(notes_dir, root)
    notes.mkdir(parents=True, exist_ok=True)
    config = dict(DEFAULTS)
    try:
        config['paper_notes_folder'] = notes.relative_to(root).as_posix() or '.'
    except ValueError:
        config['paper_notes_folder'] = str(notes)
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open('x', encoding='utf-8') as stream:
        json.dump(config, stream, ensure_ascii=False, indent=2)
        stream.write('\n')
    return target


def obsidian_vault_path():
    # Compatibility name for old scripts; this is now a plain project output root.
    return load_config()['resolved_vault']


def paper_notes_dir():
    return load_config()['resolved_notes']


def concepts_dir():
    config = load_config()
    return resolve_path(config['concepts_folder'], config['resolved_notes'])


def zotero_path(key, is_file=False):
    config = load_config()
    if not config['zotero_enabled']:
        raise ConfigError('Zotero is disabled in the project configuration; this Zotero-specific script is not applicable.')
    path = resolve_path(config[key], config['project_root'])
    if not (path.is_file() if is_file else path.is_dir()):
        raise ConfigError(f'Zotero path is unavailable: {path}')
    return path


def zotero_db_path():
    return zotero_path('zotero_db_path', is_file=True)


def zotero_storage_dir():
    return zotero_path('zotero_storage_path')


_TEMP_DIR = None


def _remove_temp_dir():
    global _TEMP_DIR
    if _TEMP_DIR is not None:
        shutil.rmtree(_TEMP_DIR, ignore_errors=True)
        _TEMP_DIR = None


def temp_dir():
    """本进程共用的临时目录，进程退出时自动删除。

    此前每次调用都新建一个 mkdtemp 目录且无人回收，跑一次就在系统临时目录里
    永久留下一份（其中还包含拷进来的完整 Zotero 库副本）。改为每进程只建一次
    并注册 atexit 清理；仍然按进程隔离，不会与并发运行互相覆盖。
    """
    global _TEMP_DIR
    if _TEMP_DIR is None or not _TEMP_DIR.is_dir():
        _TEMP_DIR = Path(tempfile.mkdtemp(prefix='paper-reader-'))
        atexit.register(_remove_temp_dir)
    return _TEMP_DIR


def temp_file_path(name):
    if Path(name).name != name:
        raise ConfigError('Expected a temporary filename, not a path')
    return temp_dir() / name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=('discover', 'show', 'init'))
    parser.add_argument('--project', default=None)
    parser.add_argument('--notes-dir')
    args = parser.parse_args()
    try:
        if args.command == 'discover':
            result = discover(args.project)
        elif args.command == 'show':
            result = load_config(args.project)
        else:
            if not args.notes_dir:
                parser.error('init requires --notes-dir chosen by the user or a unique existing candidate')
            result = {'config': str(initialize(args.project, args.notes_dir))}
        print(json.dumps(result, ensure_ascii=False, indent=2, default=str))
    except ConfigError as error:
        print(str(error), file=sys.stderr)
        return 2
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
