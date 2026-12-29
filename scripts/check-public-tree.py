#!/usr/bin/env python3
"""Check the intended source distribution, not an entire personal workspace."""
from pathlib import Path
import hashlib
import json
import re
import sys

root = Path(__file__).resolve().parents[1]
public_paths = {
    '.gitignore',
    'LICENSE',
    'README.md',
    'docs/BUILD.md',
    'docs/ITERATIONS.md',
    'docs/PROJECT-CASE.md',
    'docs/SOURCE-NOTES.md',
    'docs/VALIDATION.md',
    'mobile-sync/Info/iOS-Info.plist',
    'mobile-sync/Info/macOS-Info.plist',
    'scripts/check-public-tree.py',
    'scripts/smoke-test.sh',
    'xcode-app/iOS/Assets.xcassets/Contents.json',
    '萱萱写作.xcodeproj/project.pbxproj',
    '萱萱写作.xcodeproj/xcshareddata/xcschemes/萱萱写作-iOS.xcscheme',
    '萱萱写作.xcodeproj/xcshareddata/xcschemes/萱萱写作-macOS.xcscheme',
}
source_dirs = {'native-writing-app/Sources', 'mobile-sync/Sources/XuanxuanCore', 'xcode-app/iOS', 'Tests'}
# Changes to bundled writing or pictures require review before distribution.
reviewed = {
    'Examples/DemoWorkspace/projects/lighthouse-demo/README.md':
        '9ea0efb1f976cab51a36b66d31843214c9caf6a675c3bc6fc73a252b082f467d',
    'Examples/DemoWorkspace/projects/lighthouse-demo/drafts/第001章-退回的信.md':
        'e786abe20f7b1b2e78e1e6cef38903e6a313e6212e708b8e5622bf259d85d193',
    'Examples/DemoWorkspace/projects/lighthouse-demo/drafts/第002章-灯室里的刻度.md':
        '0b4b32deacf3e0f38fe45a3357eafc708a0ed43b607ae5d42e9a74c17c650b23',
    'Examples/DemoWorkspace/projects/lighthouse-demo/drafts/第003章-最后一班渡船.md':
        '23fe8ea90fbe0d72dde0563f9768a767c7afee8233ce1b7bfde50265b7e516b3',
    'Examples/DemoWorkspace/projects/lighthouse-demo/notes/作品大纲.md':
        '8f2481dfeed15fe154bde407648994531399bf3205f6d7883494ae0e360e230e',
    'Examples/DemoWorkspace/projects/lighthouse-demo/notes/作品设定.md':
        '57645da3a44c9ac6253e166f6abe3f1d4424fdb39b941721047fbd58ef65d7e7',
    'Examples/DemoWorkspace/projects/lighthouse-demo/notes/港口广播.txt':
        'add00a7ee98088869666aabcd7666b347daf9b51f030d6279d06cad380d3d2ec',
    'Examples/DemoWorkspace/projects/lighthouse-demo/notes/灵感记录.md':
        'd0e87234da5fd76397d94e0bfb8e52e6cc0acf9b528cd62e0783f5c7ee0d3ccc',
    'Examples/DemoWorkspace/projects/lighthouse-demo/notes/角色设定.md':
        '796c92d12fd16eea3ec9981642ff47cd617ad9b38c1f72041c4c5343b4ce5e13',
    'Examples/DemoWorkspace/projects.json':
        '39f0fd99f2121a9b027379038a80bd1bf9b3919844df6bbcbf1531be9aba2ad4',
    'docs/screenshots/iphone-bookshelf.png':
        'ff3961ac4476eb74a482a290d254bab74d6611c14346904da698190088c2895e',
    'docs/screenshots/mac-bookshelf.png':
        '46da2648695744a32cd655bc77c72119769b8c733770a43dce4ef91f9ec8ba0b',
    'docs/screenshots/mac-reference.png':
        '566ac79c546535ea5b2479634405ee33f952ce165584442186c87ccfed8bd9d1',
}
private_terms = re.compile(
    r'简历|面试|求职|应聘|投递岗位|自我介绍|cover[ _-]?letter|résumé|\b(?:resume|cv)\.(?:md|txt|pdf|docx?)\b', re.I
)
excluded = {'.git', '.demo-data', '.validation', 'build', 'DerivedData', '.build', '__pycache__'}
errors = []
files = []
for path in root.rglob('*'):
    rel = path.relative_to(root)
    if any(part in excluded for part in rel.parts):
        continue
    if path.is_symlink():
        errors.append(f'symlink: {rel}')
        continue
    if not path.is_file():
        continue
    files.append(rel)
    key = rel.as_posix()
    is_source = rel.parent.as_posix() in source_dirs and path.suffix == '.swift'
    if key not in public_paths and key not in reviewed and not is_source:
        errors.append(f'unreviewed path: {rel}')
        continue
    if key in reviewed:
        if hashlib.sha256(path.read_bytes()).hexdigest() != reviewed[key]:
            errors.append(f'changed sample or screenshot: {rel}')
        if path.suffix == '.png':
            continue
    text = path.read_text(encoding='utf-8')
    if key != 'scripts/check-public-tree.py' and private_terms.search(key + '\n' + text):
        errors.append(f'personal material: {rel}')
    if re.search(r'[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}', text):
        errors.append(f'email address: {rel}')
    absolute_home = '/' + 'Users' + '/'
    if absolute_home in text or '\\/' + 'Users' + '\\/' in text:
        errors.append(f'absolute home path: {rel}')
    if re.search(r'DEVELOPMENT_TEAM\s*=\s*(?!""\s*;)[A-Za-z0-9]{5,}', text):
        errors.append(f'personal signing team: {rel}')
    if re.search(r'\b(?:sk-[A-Za-z0-9_-]{20,}|github_pat_[A-Za-z0-9_]{20,}|ghp_[A-Za-z0-9]{20,})\b', text):
        errors.append(f'possible credential: {rel}')
for missing in (public_paths | reviewed.keys()) - {p.as_posix() for p in files}:
    errors.append(f'missing public file: {missing}')
if errors:
    print('\n'.join(errors))
    sys.exit(1)
registry = json.loads((root/'Examples/DemoWorkspace/projects.json').read_text())
if len(registry['projects']) != 1 or registry['projects'][0]['id'] != 'lighthouse-demo':
    errors.append('unexpected example project')
for project in registry['projects']:
    if project['path'] != 'projects/lighthouse-demo':
        errors.append('nonportable sample path')
    drafts = list((root/'Examples/DemoWorkspace'/project['path']/'drafts').glob('*.md'))
    if len(drafts) != 3:
        errors.append('expected three fictional chapters')
if errors:
    print('\n'.join(errors))
    sys.exit(1)
print(f'PASS public source tree: {len(files)} files, one fictional project, portable paths, no detected runtime data/signing identity/credential patterns')
print('Pattern checks supplement manual review; they do not establish complete provenance or detect every secret.')
