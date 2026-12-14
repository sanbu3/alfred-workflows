#!/usr/bin/python3
"""Finder Tools for Alfred. No third-party runtime dependencies."""
import fnmatch
import ctypes
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import unicodedata

ROOT = Path(__file__).resolve().parent
TEMPLATES = ROOT / 'templates'
TEXT_EXT = {'txt', 'md', 'markdown', 'csv', 'tsv', 'py', 'js', 'ts', 'tsx', 'jsx', 'html', 'css', 'scss', 'json', 'yaml', 'yml', 'toml', 'xml', 'tex', 'bib', 'r', 'R', 'sh', 'sql', 'swift', 'log', 'gitignore'}
PACKAGES = {'.app', '.bundle', '.framework', '.photoslibrary', '.pages', '.numbers', '.key', '.rtfd', '.xcodeproj', '.xcworkspace'}
FINDER_PATH = '''tell application "Finder"
if (count of Finder windows) is 0 then return POSIX path of (path to desktop folder)
try
set folderPath to POSIX path of (target of front Finder window as alias)
on error
return POSIX path of (path to desktop folder)
end try
return folderPath
end tell'''


def run(args):
    return subprocess.run(args, capture_output=True, text=True, timeout=12)


def finder_folder():
    # An explicit override is only used by local tests, never configured in Alfred.
    override = os.environ.get('FINDER_TOOLS_TEST_DIR')
    if override:
        folder = Path(override)
    else:
        p = run(['/usr/bin/osascript', '-e', FINDER_PATH])
        if p.returncode:
            raise ValueError('请允许 Alfred 控制 Finder')
        folder = Path(p.stdout.strip())
    if not folder.is_dir():
        raise ValueError('目标不是可访问的实际文件夹')
    return folder.resolve()


def output(items, **kwargs):
    print(json.dumps(dict(items=items, skipknowledge=True, **kwargs), ensure_ascii=False))


def invalid(title, subtitle=''):
    return {'title': title, 'subtitle': subtitle, 'valid': False}


def clean_name(raw):
    name = raw.strip()
    # Quotes are optional, shell characters stay literal.
    if len(name) >= 2 and name[0] == name[-1] and name[0] in "\"'":
        name = name[1:-1]
    if not name or name in ('.', '..'):
        raise ValueError('请输入名称，例如 mk 笔记.md、mkd 实验数据、mko 1.pdf')
    if '/' in name or ':' in name or any(ord(c) < 32 for c in name):
        raise ValueError('名称不能含 /、冒号或控制字符；一次只创建当前目录的一个项目')
    if len(os.fsencode(name)) > 255:
        raise ValueError('名称过长，请缩短后重试')
    return name


def creation_spec(mode, raw):
    force_dir = mode == 'mko' and raw.strip().endswith('/')
    if force_dir:
        raw = raw.strip()[:-1]
    name = clean_name(raw)
    kind = 'folder' if mode == 'mkd' or force_dir or (mode == 'mko' and not Path(name).suffix) else 'file'
    return name, kind, mode == 'mko'


def content_for(name):
    ext = Path(name).suffix.lower().lstrip('.')
    template = TEMPLATES / ('blank.' + ext)
    if template.is_file():
        return template.read_bytes(), '有效空白 ' + ext.upper() + ' 文档'
    defaults = {'json': b'{}\n', 'xml': b'<?xml version="1.0" encoding="UTF-8"?>\n<root/>\n', 'html': b'<!doctype html>\n<html lang="zh-CN"><head><meta charset="utf-8"><title></title></head><body></body></html>\n'}
    if ext in defaults:
        return defaults[ext], ext.upper() + ' 初始文档'
    if not ext or ext in {x.lower() for x in TEXT_EXT} or name.startswith('.'):
        return b'', '空白文本文件'
    return b'', '零字节占位文件（此扩展名没有内置模板，不能直接作为有效文档打开）'


def payload(**values):
    return json.dumps(values, ensure_ascii=False)


def display_folder(folder):
    if folder == Path.home() / 'Desktop':
        return '桌面'
    return str(folder).replace(str(Path.home()) + '/', '~/', 1)


def creation_icon(name, kind):
    if kind == 'folder':
        return {'type': 'filetype', 'path': 'public.folder'}
    extension = Path(name).suffix.lower().lstrip('.')
    if not extension:
        return {'type': 'filetype', 'path': 'public.data'}
    # Ask Launch Services for the type registered on this Mac, including custom types.
    cf = ctypes.CDLL('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation')
    cs = ctypes.CDLL('/System/Library/Frameworks/CoreServices.framework/CoreServices')
    cf.CFStringCreateWithCString.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_uint32]
    cf.CFStringCreateWithCString.restype = ctypes.c_void_p
    cs.UTTypeCreatePreferredIdentifierForTag.argtypes = [ctypes.c_void_p] * 3
    cs.UTTypeCreatePreferredIdentifierForTag.restype = ctypes.c_void_p
    cf.CFStringGetCString.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long, ctypes.c_uint32]
    cf.CFStringGetCString.restype = ctypes.c_bool
    cf.CFRelease.argtypes = [ctypes.c_void_p]
    values = []
    uti = 'public.data'
    try:
        tag = cf.CFStringCreateWithCString(None, b'public.filename-extension', 0x08000100)
        ext = cf.CFStringCreateWithCString(None, extension.encode('utf-8'), 0x08000100)
        values.extend([tag, ext])
        identifier = cs.UTTypeCreatePreferredIdentifierForTag(tag, ext, None)
        values.append(identifier)
        buf = ctypes.create_string_buffer(4096)
        if identifier and cf.CFStringGetCString(identifier, buf, len(buf), 0x08000100):
            uti = buf.value.decode('utf-8')
    finally:
        for value in values:
            if value:
                cf.CFRelease(value)
    return {'type': 'filetype', 'path': uti}


def preview_create(mode, raw):
    folder = finder_folder()
    if not raw.strip():
        return output([invalid({'mk': '新建文件', 'mkd': '新建文件夹', 'mko': '新建并打开'}[mode], display_folder(folder) + ' · ⌘ 桌面')])
    name, kind, should_open = creation_spec(mode, raw)
    dest = folder / name
    note = ' · 占位文件' if kind == 'file' and content_for(name)[1].startswith('零字节') else ''
    title = ('新建并打开：' if should_open else '新建：') + name
    desktop = Path.home() / 'Desktop'
    desktop_arg = payload(action='create', folder=str(desktop), name=name, kind=kind, open=should_open)
    item = {'title': title, 'subtitle': display_folder(folder) + note + ' · ⌘ 桌面',
            'arg': payload(action='create', folder=str(folder), name=name, kind=kind, open=should_open),
            'icon': creation_icon(name, kind),
            'mods': {
                'cmd': {'title': title, 'subtitle': '桌面' + note, 'arg': desktop_arg, 'valid': True},
                'alt': {'subtitle': '创建并定位 · ' + display_folder(folder), 'arg': payload(action='create', folder=str(folder), name=name, kind=kind, open=False, reveal=True)}}}
    if os.path.lexists(dest):
        item.update(title='打开：' + name, subtitle='已存在 · ' + display_folder(folder),
                    arg=payload(action='open', path=str(dest)), icon={'type': 'fileicon', 'path': str(dest)})
        item['mods']['alt'] = {'subtitle': '在 Finder 中定位', 'arg': payload(action='reveal', path=str(dest))}
    if os.path.lexists(desktop / name):
        item['mods']['cmd'].update(title='桌面已存在：' + name, subtitle='不会覆盖', valid=False)
    output([item])


def parse_search(raw):
    explicit = None
    if '::' in raw:
        location, raw = raw.split('::', 1)
        location = location.strip()
        if len(location) >= 2 and location[0] == location[-1] and location[0] in "\"'":
            location = location[1:-1]
        explicit = Path(location).expanduser()
        if not explicit.is_absolute():
            raise ValueError('指定目录请用绝对路径或 ~/ 开头：ss ~/Documents :: *.pdf')
        if not explicit.is_dir():
            raise ValueError('指定目录不存在或无法访问：' + str(explicit))
        explicit = explicit.resolve()
    # Consume only leading flags; the rest is a literal name/pattern, including spaces and apostrophes.
    mode, recursive, hidden = 'all', True, False
    raw = raw.strip()
    while raw.startswith('-'):
        flag, _, remainder = raw.partition(' ')
        if flag == '--':
            raw = remainder.strip(); break
        if flag in ('-d', '-f'):
            mode = 'dir' if flag == '-d' else 'file'
        elif flag == '--here':
            recursive = False
        elif flag == '--all':
            hidden = True
        else:
            raise ValueError('未知选项 ' + flag + '；支持 -d、-f、--here、--all、--')
        raw = remainder.strip()
    if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in "\"'":
        raw = raw[1:-1]
    # Accept pasted Markdown-escaped wildcard patterns too.
    raw = raw.replace('\\*', '*').replace('\\?', '?')
    return explicit, mode, recursive, hidden, raw


def normalized(s):
    return unicodedata.normalize('NFC', s).casefold()


def search_paths(folder, pattern, mode='all', recursive=True, hidden=False, max_results=200, max_entries=50000, max_seconds=1.5):
    started = time.monotonic()
    wildcard = any(c in pattern for c in '*?[')
    needle = normalized(pattern)
    found, stack, visited, skipped = [], [folder], 0, 0
    truncated = False
    while stack:
        directory = stack.pop()
        try:
            with os.scandir(directory) as entries:
                for entry in entries:
                    visited += 1
                    if visited > max_entries or time.monotonic() - started > max_seconds:
                        truncated = True; break
                    if not hidden and entry.name.startswith('.'):
                        continue
                    try:
                        is_dir = entry.is_dir(follow_symlinks=False)
                    except OSError:
                        continue
                    package = is_dir and Path(entry.name).suffix.lower() in PACKAGES
                    if recursive and is_dir and not package:
                        stack.append(Path(entry.path))
                    name = normalized(entry.name)
                    match = fnmatch.fnmatchcase(name, needle) if wildcard else needle in name
                    if match and (mode == 'all' or (mode == 'dir' and is_dir) or (mode == 'file' and not is_dir)):
                        found.append((Path(entry.path), is_dir))
                        if len(found) >= max_results:
                            truncated = True; break
        except OSError:
            skipped += 1
        if truncated:
            break
        if not recursive:
            break
    found.sort(key=lambda pair: (not pair[1], normalized(str(pair[0].relative_to(folder)))))
    return found, truncated, skipped


def preview_search(raw):
    explicit, mode, recursive, hidden, pattern = parse_search(raw)
    # Retain the Finder folder while the same Alfred search session reruns.
    pinned = os.environ.get('finder_search_root')
    folder = explicit or (Path(pinned) if pinned and Path(pinned).is_dir() else finder_folder())
    if not pattern:
        return output([invalid('搜索文件或文件夹', display_folder(folder))], variables={'finder_search_root': str(folder)})
    found, partial, skipped = search_paths(folder, pattern, mode, recursive, hidden)
    items = []
    for path, is_dir in found:
        items.append({'uid': str(path), 'title': path.name,
            'subtitle': display_folder(path.parent),
            'arg': payload(action='open', path=str(path)),
            'action': {'file': str(path)}, 'quicklookurl': str(path),
            'text': {'copy': str(path)}, 'icon': {'type': 'fileicon', 'path': str(path)},
            'mods': {'alt': {'subtitle': '在 Finder 中定位', 'arg': payload(action='reveal', path=str(path))}}})
    if partial or skipped or not items:
        footer = '结果较多，请缩小范围' if partial else ('部分目录无法读取' if skipped else '没有结果')
        items.append(invalid(footer, display_folder(folder)))
    output(items, variables={'finder_search_root': str(folder)})


def preview_terminal(raw):
    if raw.strip():
        folder = Path(raw.strip().strip('"\'')).expanduser()
        if not folder.is_absolute() or not folder.is_dir():
            raise ValueError('目录不存在')
        folder = folder.resolve()
    else:
        folder = finder_folder()
    output([{
        'title': '打开终端', 'subtitle': display_folder(folder),
        'arg': payload(action='terminal', folder=str(folder)),
        'icon': {'type': 'fileicon', 'path': '/System/Applications/Utilities/Terminal.app'},
        'mods': {'cmd': {'subtitle': '桌面', 'arg': payload(action='terminal', folder=str(Path.home() / 'Desktop'))}}
    }])


def perform(data):
    action = data['action']
    if action == 'terminal':
        folder = Path(data['folder'])
        if not folder.is_absolute() or not folder.is_dir():
            raise ValueError('目录已不可用')
        # Terminal handles folder-open events by starting a session in that directory.
        # Pass the path as a separate argument: no shell interpolation or typed cd command.
        p = run(['/usr/bin/open', '-b', 'com.apple.Terminal', str(folder)])
        if p.returncode:
            raise ValueError(p.stderr.strip() or '无法打开终端')
        return ''
    if action in ('open', 'reveal'):
        target = Path(data['path'])
        if not target.exists() and not target.is_symlink():
            raise ValueError('项目已不存在，请重新搜索')
        args = ['/usr/bin/open'] + (['-R'] if action == 'reveal' else []) + [str(target)]
        p = run(args)
        if p.returncode:
            raise ValueError(p.stderr.strip() or '无法打开项目')
        return str(target)
    if action != 'create':
        raise ValueError('未知操作')
    folder = Path(data['folder'])
    name = clean_name(data['name'])
    if not folder.is_absolute() or not folder.is_dir():
        raise ValueError('原目标目录已不可用，请重新输入命令')
    path = folder / name
    if data['kind'] == 'folder':
        path.mkdir()  # Fails safely if an item, including a symlink, already exists.
    else:
        content, _ = content_for(name)
        with path.open('xb') as f:
            f.write(content)
    if data.get('open') or data.get('reveal'):
        args = ['/usr/bin/open'] + (['-R'] if data.get('reveal') else []) + [str(path)]
        p = run(args)
        if p.returncode:
            return '已创建，但无法打开：' + str(path)
    return '已创建：' + str(path)


def main():
    try:
        command = sys.argv[1]
        if command == 'act':
            print(perform(json.loads(sys.argv[2])))
        elif command == 'ss':
            preview_search(sys.argv[2] if len(sys.argv) > 2 else '')
        elif command == 'ter':
            preview_terminal(sys.argv[2] if len(sys.argv) > 2 else '')
        else:
            preview_create(command, sys.argv[2] if len(sys.argv) > 2 else '')
    except Exception as e:
        message = '同名项目已存在，未覆盖任何内容' if isinstance(e, FileExistsError) else str(e)
        if len(sys.argv) > 1 and sys.argv[1] == 'act':
            print('操作失败：' + message)
        else:
            output([invalid(message, 'Finder 工具箱 · 请检查目录和输入')])


if __name__ == '__main__':
    main()
