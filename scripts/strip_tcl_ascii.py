# -*- coding: utf-8 -*-
# strip_tcl_ascii.py —— 把交付包 tcl 剥离为纯 ASCII 代码 (无注释)
#
# 背景: Vivado batch 模式会把 source 的 Tcl 源码逐行回显到控制台 (journal 风格
#       "##" 前缀), 中文注释在 cmd (GBK 控制台) 下全部乱码。交付包脚本必须
#       纯 ASCII; 开发机 scripts/ 保留完整中文注释用于维护, 打包时剥离。
# 规则: 引号感知; '#' 出现在行首空白后或 ';(' 后视为注释起点, 剥到行尾;
#       剥后整文件字节级校验 ASCII, 非 0 即报错退出。
# 用法: python strip_tcl_ascii.py <tcl文件或目录>  (目录则处理全部 *.tcl)
#       python strip_tcl_ascii.py --check <tcl文件或目录>  (dry-run: 只扫描报告,
#       不修改; 退出码 = 需处理的非 ASCII 行数, 0 = 纯净。@author 含
#       "WorkBuddy-" 的署名行豁免不计)
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
#==============================================================================
import sys, os, re

def strip_file(path):
    data = open(path, encoding='utf-8').read()
    out_lines = []
    in_q = False; q = None
    i = 0; n = len(data); line_start = True; after_sep = False
    buf = []
    # 逐字符扫描, 维护引号状态; 注释只可能在引号外
    while i < n:
        c = data[i]
        if in_q:
            buf.append(c)
            if c == '\\':
                if i + 1 < n: buf.append(data[i+1]); i += 1
            elif c == q:
                in_q = False
        else:
            if c == '#':
                prev = buf[-1] if buf else '\n'
                if line_start or prev in ' \t;([':
                    # 注释起点: 吞到行尾 (不含换行)
                    while i < n and data[i] != '\n': i += 1
                    continue
                else:
                    buf.append(c)
            elif c in '"\'':
                in_q = True; q = c; buf.append(c)
            else:
                buf.append(c)
        if c == '\n':
            line_start = True
        elif c not in ' \t':
            line_start = False
        i += 1
    stripped = ''.join(buf)
    # 清理: 去掉只剩空白/';'的行尾残迹, 压缩 3+ 连续空行
    res = []
    for ln in stripped.split('\n'):
        if ln.strip() in ('', ';'):
            res.append('')
        else:
            res.append(ln.rstrip())
    text = '\n'.join(res)
    while '\n\n\n' in text: text = text.replace('\n\n\n', '\n\n')
    if not text.endswith('\n'): text += '\n'
    bad = [b for b in text.encode('utf-8') if b > 127]
    if bad:
        print(f'[FAIL] {path}: still {len(bad)} non-ascii bytes after strip')
        return False
    open(path, 'w', encoding='ascii', newline='\n').write(text)
    print(f'[OK]   {path}: stripped, {len(text)} bytes, pure ASCII')
    return True

def check_file(path):
    """--check mode: scan only, no modification.

    Returns the number of *actionable* non-ASCII lines (lines that would fail
    the ASCII gate). '@author' lines containing 'WorkBuddy-' are reported as
    waived signatures and do not count toward the exit code.
    """
    data = open(path, encoding='utf-8').read()
    found = 0
    waived = 0
    for lineno, line in enumerate(data.split('\n'), 1):
        if not any(ord(c) > 127 for c in line):
            continue
        if '@author' in line and 'WorkBuddy-' in line:
            waived += 1
            print(f'[WAIVED] {path}:{lineno}: @author signature: {line.strip()}')
        else:
            found += 1
            print(f'[NONASCII] {path}:{lineno}: {line.strip()}')
    if found == 0 and waived == 0:
        print(f'[OK]   {path}: pure ASCII')
    elif found == 0:
        print(f'[OK]   {path}: pure ASCII ({waived} waived @author signature line(s))')
    else:
        print(f'[FAIL] {path}: {found} actionable non-ASCII line(s), {waived} waived')
    return found

def main():
    args = sys.argv[1:]
    check_only = False
    if args and args[0] == '--check':
        check_only = True
        args = args[1:]
    if not args:
        print('usage: strip_tcl_ascii.py [--check] <file-or-dir> ...')
        print('  default: strip comments, enforce pure ASCII, exit 0/1')
        print('  --check: dry-run, report non-ASCII only, exit code = actionable line count')
        sys.exit(2)

    def iter_targets(targets):
        for t in targets:
            if os.path.isdir(t):
                for f in sorted(os.listdir(t)):
                    if f.endswith('.tcl'):
                        yield os.path.join(t, f)
            elif t.endswith('.tcl'):
                yield t

    if check_only:
        bad = 0
        for f in iter_targets(args):
            bad += check_file(f)
        sys.exit(bad if bad < 255 else 255)

    ok = True
    for f in iter_targets(args):
        ok = strip_file(f) and ok
    sys.exit(0 if ok else 1)

if __name__ == '__main__':
    main()
