#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""
 Copyright (c) [2026] Huawei Technologies Co.,Ltd.ALL rights reserved.
 This program is licensed under Mulan PSL v2.
 You can use it according to the terms and conditions of the Mulan PSL v2.
          http://license.coscl.org.cn/MulanPSL2
 THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
 EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
 MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 See the Mulan PSL v2 for more details.

 @Desc : 扫描 testcases 下的 mugen 脚本，找出「断言永远通过 / 永远失败 / 静默空转」这类假绿写法。

CHECK_RESULT 的判错语义（libs/locallibs/common_lib.sh）：mode=0 时「不等即失败」，
mode≠0 时「相等即失败」。因此只有 actual 与 expect 同时是字面量时，
比较结果才与运行期无关（恒真或恒假）。

规则：
  FG000 error   扫描范围内的文件数为 0（`--root` 指错，或在 Windows 上误传
                `/tmp/...` 这类 MSYS 路径时最常见）。没有文件就没有规则可跑，
                结果恒为空，等于静默放行。扫描 0 个文件即判红并 rc=1；确需空扫描
                时必须显式传 `--allow-empty`（rc 仍为 0，并打印
                `FG000 ok (empty scan allowed)`）。这条在跑任何其它规则之前判定。
  FG001 error   actual/expect 均为字面量且按 mode 计算恒真（永不失败）
                例：0 0 0（mode 0，相等即通过）、1 0 1（mode 1，不等即通过）、x x 0
  FG002 info    actual/expect 均为字面量且按 mode 计算恒假（永远失败）
                例：1 0 0、0 1 0（mode 0，不等即失败）、0 0 1、1 1 1（mode 1，相等即失败）
                注意 1 1 1 属本类，不是 FG001：mode≠0 时相等才失败，所以 1 1 1 恒红。
  FG003 error   actual 是 $?，且紧邻上文语句是 echo/true/printf/LOG_*/: 且不含管道
  FG004 error   actual 是 $?，且紧邻上文语句是 VAR=$? 赋值（返回值已被取走）
  FG005 error   CHECK_RESULT 语句含 `|| true` / `|| :`
  FG007 warning grep -v / ! grep / grep -c ... == 0 作通过判据，且同文件无正对照
  FG008 error   断言真失效：0 个参数（common_lib.sh 走 `Missing parameter error code`
                分支），或第 3 个位置存在且不是整数字面量（典型形态
                `CHECK_RESULT 127 0 "msg"`：message 顶掉 mode，`[ "$mode" -eq 0 ]`
                报错走 else，预期比较不再执行）
  FG009 warning 「已消失」类断言（still attached/present/mounted/exists/active）在
                同一函数内找不到先于它的释放/删除动作（losetup -d、umount、rm -f、
                sed -i ... d、systemctl stop、userdel、从备份还原等）。这类断言
                结构上只能靠"别的地方已经做过"才成立，等于把假绿换个位置。
  FG010 error   EXECUTE_T 出现多于 1 次，或唯一一次不是行首 `EXECUTE_T=` 赋值。
                mugen.sh 用 `grep -w --fixed-strings EXECUTE_T | awk -F '=' '{print $NF}'`
                取超时，注释与 `${EXECUTE_T}` 引用同样被 grep 命中；第二次出现后
                time_out 变成多行，未加引号的 `SLEEP_WAIT $TIMEOUT` 把多出来的词当成
                参数，实测 `--mode '10000'`、`--mode '['`、`只支持小时(h)` 三种症状
                同一根因。所以整个用例只能有一处 EXECUTE_T，且必须是行首赋值。
                误报面是有意保留的：注释里提到 EXECUTE_T 也算违规，因为 mugen.sh
                的 grep 不区分注释（上游 openscap 的 scanning_system 就踩在注释里）。
                不要为了让这类命中消失而把规则改成跳过注释。
  FG011 error   下列函数体内出现 `exit 0`。判定走 shell 词法，不看文本，所以
                注释、LOG_INFO 文案、echo 出来的 fixture、grep "exit 0" 都不算。
                  pre_test       mugen 把 exit 0 记成 passed，环境缺工具的用例在
                                 缺工具的机器上假通过、什么都没测（实测 5 个
                                 *_optional 用例）。
                  config_params  common_lib.sh 无条件先调它，比 pre_test 更隐蔽：
                                 用例还没跑到 pre_test/run_test 就被记 passed。
                  run_test       exit 0 只有"跳过"和"提前成功"两种用途；前者用
                                 exit 255 + LOG_WARN，后者写 `return 0` 更清楚。
                post_test 不纳入：那里 exit 0 只提前结束清理，不改变判定。
  FG012 warning 1/2 个参数，或 3 个参数且 mode 是整数字面量：common_lib.sh 对
                expect/mode 有缺省值（`expect_result=${2-0}` / `mode=${3-0}`），
                断言照常工作，只是失败时没有 message。只报 warning、不进
                gating/baseline，避免用存量噪声废掉 FG008 这道门禁。
  FG013 warning FG008 命中（mode 位非整数）**且** expect 位是引号内的字符串
                字面量（不是数字、不是 `$var`、不是 `$(...)`）。common_lib.sh
                在 mode 非整数时走 else 分支，执行
                `test "$actual_result"x == "$expect_result"x`。
                expect 是常量字符串 + mode 非整数 ⇒ 该比较对数值型 actual
                永不成立 ⇒ 恒真；若 actual 也是字符串，理论上仍可能相等，
                这条规则覆盖不到——不需要覆盖，因为那种写法本身不是错误。
                典型形态 `CHECK_RESULT $? "Test passed!" "Test failed!"`。
                这是充分条件、不是充要条件：不命中 FG013 不代表断言没有问题。
                只报 warning、不进 gating/baseline，避免用存量噪声废掉 FG008。
  FG015 error   pre_test() 体内、括号深度 0 的裸 `exit 0`。mugen 把它记成 passed，
                环境检查失败却什么都没测。判定走 shell 词法：注释、单/双引号
                字符串、here-doc 正文、反引号命令替换内部不算；`(...)`、`$(...)`、
                `{...}` 深度 > 0 的位置不算；`if/elif/else` 分支内的 `exit 0`
                是有条件跳过，不算。初始不进 baseline（存量应为 0）。
  FG014 error   **恒通过**形态：actual 与 expect 都是字面整数且相等，且 mode 为 0
                或缺省（即 `CHECK_RESULT 0 0 0`，也包括 `CHECK_RESULT 0 0`）。
                common_lib.sh 在 mode=0 时做 `test "$actual"x != "$expect"x`：
                两边写死且相等 ⇒ 比较恒不成立 ⇒ 断言永远不会失败，与运行期无关。
                不判（同一个"写死"家族里属于设计意图的形态）：
                  `1 0 0`、`124 0 0`  —— 期望失败/超时分支，恒红是有意的；
                  `0 0 1`              —— mode=1 时相等才失败，恒红同样有意
                                          （xz 压缩级别两处，另有站点豁免兜底）；
                  首参或次参含 `$?`/`${...}`/`$(...)`/`$var` —— 值运行期才知道。
                为什么只扫源码、不看日志：`bash -x` 的 trace 会把
                `CHECK_RESULT $? 0 1` 展开成 `CHECK_RESULT 1 0 1`（$? 那时已经是
                数字），用日志反推会把全部合法写法判红，必然假阳性；判定必须在
                源码层做。
                豁免是**站点级**，锚是「文件 + 该行 strip 后原文」逐字相等，不是行号：
                行号锚在"前面加一行注释/改缩进"时制造假红，进而诱导人按文件整体豁免；
                内容锚只在语义/文案真的变了时才红——所以**这两行的文案被改动
                （例如 level 9 -> level 6）会重新判红，属预期行为**，改文案要同步改
                FG014_EXEMPTIONS，不允许整文件豁免。当前豁免只有 xz 压缩级别用例的
                两处"故意恒红"分支（level 9/6 必须大于 level 1，用 mode=1 + actual=0
                表达）。豁免表里每条都必须写理由。
  CHECK_RESULT 的实参按 shell 词法切分：双引号内嵌套的 `$(...)`、其中的
  再一层双引号、`\"`/`\'` 转义、`awk -F '"'` 都算同一个实参，不按空格裸切。
  包装函数 `CHECK_RESULT "$1" "$2" "$3" "$4"`（实参全是与位置一一对应的
  裸位置变量）的判据取决于调用者，静态无法判定，整条跳过、不进 baseline。

退出码：error 级违规（扣除 baseline）> 0 时为 1；warning/info 不影响退出码。
FG009 只打 WARN：new-findings=<n> 是本次不在基线的条数，baseline-hits=<n> 是已在
基线的存量，两者都只出现在报告里，退出码不受影响（棘轮先收敛存量，再谈阻塞）。
"""

import argparse
import contextlib
import hashlib
import io
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

TARGET_DIR = "testcases"
SCRIPT_SUFFIX = ".sh"
DEFAULT_BASELINE = os.path.join(".github", "false_green_baseline.txt")

ERROR = "error"
WARNING = "warning"
INFO = "info"

RULE_SEVERITY = {
    "FG000": ERROR,
    "FG001": ERROR,
    "FG002": INFO,
    "FG003": ERROR,
    "FG004": ERROR,
    "FG005": ERROR,
    "FG007": WARNING,
    "FG008": ERROR,
    "FG009": WARNING,
    "FG010": ERROR,
    "FG011": ERROR,
    "FG012": WARNING,
    "FG013": WARNING,
    "FG014": ERROR,
    "FG015": ERROR,
}

RULE_DESC = {
    "FG000": "no script files were scanned (wrong --root, or a MSYS /tmp/... path on Windows); an empty scan silently passes every rule",
    "FG001": "literal actual/expect with mode makes the comparison always true; the assertion can never fail",
    "FG002": "literal actual/expect with mode makes the comparison always false; the assertion always records a failure",
    "FG003": "actual is $? but the previous statement is echo/true/printf/LOG_*/: which cannot fail meaningfully",
    "FG004": "actual is $? but the previous statement is VAR=$? (the return code was already consumed)",
    "FG005": "CHECK_RESULT is followed by `|| true` / `|| :`, so every failure is swallowed",
    "FG007": "negative grep (-v / ! grep / `grep -c ... == 0`) is the pass criterion and the file has no positive grep control",
    "FG008": "CHECK_RESULT cannot work: no arguments, or the mode slot holds a non-integer (usually the failure message)",
    "FG009": "a gone/released/deleted assertion runs before the action that makes it true, or in a function that has no such action",
    "FG010": "EXECUTE_T occurs more than once, or its only occurrence is not a leading `EXECUTE_T=` assignment; mugen.sh turns every hit into one more line of the timeout",
    "FG011": "`exit 0` in pre_test() makes mugen record the case as passed even though the environment check failed and nothing was tested",
    "FG012": "CHECK_RESULT has no failure message (1/2 arguments or 3 with an integer mode); defaults make the assertion work but failures are undiagnosable",
    "FG013": "FG008 (non-integer mode) plus a quoted string expect: the else-branch string comparison never holds for a numeric actual, so the assertion always passes (sufficient, not necessary)",
    "FG014": "always-pass shape: actual and expect are the same literal integer and mode is 0 (or omitted), so `test actual != expect` is constantly false and the assertion can never fail",
    "FG015": "`exit 0` at bracket depth 0 in pre_test() makes mugen record the case as passed without testing anything",
}

# FG014 的站点级豁免：(文件, 该行 strip 后原文, 理由)。
# 锚必须是行原文而不是行号：行号锚随"加一行注释/改缩进"失效，会制造假红。
# 文案改动 = 语义/文案真的变了 ⇒ 重新判红，属预期行为，改文案时同步改这张表。
# 不允许按文件整体豁免：一个文件里只要有一处真正的恒通过断言，就必须被抓住。
# 注意：FG014 已收窄为"恒通过"形态，下面两条 `0 0 1`（mode=1，属"故意恒红"）
# 本来就不会被规则命中；保留它们是站点级白纸黑字 + 将来放宽规则时的兜底，
# 同时死条目检查（行原文找不到即 FAIL）保证它们不会腐烂成"看起来在豁免"。
FG014_EXEMPTIONS = (
    (
        "testcases/function-test-mugen/pkgs-test/xz/oe_test_xz_compression_level.sh",
        'CHECK_RESULT 0 0 1 "level 9 output is larger than level 1"',
        "level 9 输出须大于 level 1；mode=1 + actual=0 ⇒ 故意恒红",
    ),
    (
        "testcases/function-test-mugen/pkgs-test/xz/oe_test_xz_compression_level.sh",
        'CHECK_RESULT 0 0 1 "level 6 output is larger than level 1"',
        "level 6 输出须大于 level 1；同上",
    ),
)

# FG014 扫描范围：用例 + 共享 lib（libs/ 下的 CHECK_RESULT 包装与公共断言同样适用）
FG014_TARGET_DIRS = ("testcases", "libs")


# 这些命令的退出码恒为 0（或与断言无关），紧跟其后的 `CHECK_RESULT $?` 必然通过
VACUOUS_COMMANDS = frozenset(
    ("echo", "true", "printf", "LOG_INFO", "LOG_WARN", "LOG_ERROR", ":")
)

ASSIGN_RC_RE = re.compile(r"^(?:local\s+|export\s+|declare\s+)?[A-Za-z_][A-Za-z0-9_]*=\$\?$")
INT_RE = re.compile(r"^-?[0-9]+$")
POSITIONAL_ARG_RE = re.compile(r"^\$(?:([1-9][0-9]*)|\{([1-9][0-9]*)\})$")
GLOB_CHARS = "*?["

SHELL_CONTINUATION_ENDINGS = ("\\", "|", "&&", "||")

FUNC_DEF_RE = re.compile(
    r"^\s*(?:function\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:\(\s*\))?|([A-Za-z_][A-Za-z0-9_]*)\s*\(\s*\))\s*\{\s*$"
)

# FG009：短语 -> (标签, 所需动作的说明, 动作正则, 是否要求动作提到同一对象)。
# 只覆盖"已消失"这一族，不做通用静态分析。前四条与 mdadm 是专用释放动作，
# 出现即可；通用删除动作（rm/rmdir/sed -i/cp 回备份）太宽，要求动作行提到
# 断言里的同一个路径或变量，否则 `rmdir "${MNT}"` 会替 /etc/exports 的断言背书。
FG009_OBJECT_RE = re.compile(r"\$\{[A-Za-z_][A-Za-z0-9_]*\}|/[A-Za-z0-9_.${}/-]+")
FG009_MARKER_ACTIONS = (
    (
        re.compile(r"\bstill attached\b", re.IGNORECASE),
        "still attached",
        "`losetup -d`",
        re.compile(r"\blosetup\b[^|;&]*\s(?:-d\b|--detach\b)"),
        False,
    ),
    (
        re.compile(r"\bstill mounted\b", re.IGNORECASE),
        "still mounted",
        "`umount`",
        re.compile(r"\bumount\b"),
        False,
    ),
    (
        re.compile(r"\bstill active\b", re.IGNORECASE),
        "still active",
        "`systemctl stop/disable/mask`",
        re.compile(r"\bsystemctl\b[^|;&]*\b(?:stop|disable|mask)\b"),
        False,
    ),
    (
        re.compile(r"\bstill exported\b", re.IGNORECASE),
        "still exported",
        "`exportfs -r` / `exportfs -u`",
        re.compile(r"\bexportfs\b[^|;&]*\s-(?:r\b|u\b)"),
        False,
    ),
    (
        re.compile(r"\bstill present in /proc/mdstat\b", re.IGNORECASE),
        "still present in /proc/mdstat",
        "`mdadm --stop`",
        re.compile(r"\bmdadm\b[^|;&]*\s(?:--stop\b|-S\b)"),
        False,
    ),
    (
        re.compile(r"\bstill (?:present|exists?)\b", re.IGNORECASE),
        "still present / still exists",
        "`rm -f` / `rmdir` / `sed -i ... d` / `userdel` / restoring a `*bak*` file",
        re.compile(
            r"\b(?:rm\s+-[A-Za-z]*[rf]\b|rmdir\b|userdel\b|gpasswd\s+-d\b|"
            r"ip\s+netns\s+del\b|ip\s+link\s+del\b|nft\s+(?:delete|flush)\b|"
            r"dnf\s+(?:-y\s+)?remove\b|rpm\s+-e\b|sed\s+-i\b[^|;&]*\bd\b|"
            r"(?:cp|mv)\s+-f\b[^|;&]*\b(?:bak|backup|\.orig|\.save)\b)"
        ),
        True,
    ),
)

# FG010：grep -w 的单词边界是 [A-Za-z0-9_]，`${EXECUTE_T}`、`"EXECUTE_T=$x"` 都算命中。
EXECUTE_T_RE = re.compile(r"(?<![A-Za-z0-9_])EXECUTE_T(?![A-Za-z0-9_])")
EXECUTE_T_ASSIGN_RE = re.compile(r"^[ \t]*EXECUTE_T=")


class Finding(object):
    """一条扫描结果。"""

    __slots__ = ("path", "line", "rule", "severity", "message", "fingerprint", "anchor")

    def __init__(self, path, line, rule, message, fingerprint=None):
        self.path = path
        self.line = line
        self.rule = rule
        self.severity = RULE_SEVERITY[rule]
        self.message = message
        self.fingerprint = fingerprint
        self.anchor = None

    @property
    def key(self):
        # FG009/FG014 自带内容指纹；其余规则用片段锚（见 apply_anchor_keys），
        # 没有片段锚时退回旧的行号锚（自测里手工构造的 Finding 会走到这里）。
        if self.fingerprint:
            return self.fingerprint
        if self.anchor:
            return self.anchor
        return "%s:%d:%s" % (self.path, self.line, self.rule)

    def format(self):
        return "%s %s %s:%d: %s" % (
            self.severity.upper(),
            self.rule,
            self.path,
            self.line,
            self.message,
        )


def _find_repo_root(start_dir):
    """从脚本位置向上找含 testcases 的仓库根，避免依赖调用者 cwd。"""
    current = os.path.realpath(start_dir)
    while True:
        if os.path.isdir(os.path.join(current, TARGET_DIR)):
            return current
        parent = os.path.dirname(current)
        if parent == current:
            break
        current = parent
    return os.path.realpath(os.path.join(start_dir, os.pardir, os.pardir))


def strip_comment(line):
    """去掉行内 shell 注释，保留引号内的 #（${var#x} 也不算注释）。"""
    out = []
    quote = None
    i = 0
    length = len(line)
    while i < length:
        char = line[i]
        if quote:
            out.append(char)
            if char == "\\" and quote == '"' and i + 1 < length:
                out.append(line[i + 1])
                i += 2
                continue
            if char == quote:
                quote = None
            i += 1
            continue
        if char in "'\"":
            quote = char
            out.append(char)
            i += 1
            continue
        if char == "#" and (i == 0 or line[i - 1] in " \t;|&("):
            break
        if char == "\\" and i + 1 < length:
            out.append(char)
            out.append(line[i + 1])
            i += 2
            continue
        out.append(char)
        i += 1
    return "".join(out)


def tokenize(code):
    """把一段 shell 代码切成 (kind, raw) 序列；kind 为 word 或 op。

    只切分对判定有意义的操作符：; && || | ( ) 以及独立的 !。
    引号、$(...)、${...} 内的内容都保留在同一个 word 里。
    """
    tokens = []
    i = 0
    length = len(code)
    while i < length:
        char = code[i]
        if char in " \t\r":
            i += 1
            continue
        if char == ";" and not code[i:i + 2] == ";;":
            tokens.append(("op", ";"))
            i += 1
            continue
        if code[i:i + 2] == ";;":
            tokens.append(("op", ";;"))
            i += 2
            continue
        if code[i:i + 2] == "&&":
            tokens.append(("op", "&&"))
            i += 2
            continue
        if code[i:i + 2] == "||":
            tokens.append(("op", "||"))
            i += 2
            continue
        if char == "|":
            tokens.append(("op", "|"))
            i += 1
            continue
        if char == "&":
            tokens.append(("op", "&"))
            i += 1
            continue
        if char in "()":
            tokens.append(("op", char))
            i += 1
            continue
        if char == "!" and (i + 1 >= length or code[i + 1] in " \t"):
            tokens.append(("op", "!"))
            i += 1
            continue
        # word：一直吃到空白或未加引号的操作符
        start = i
        while i < length:
            char = code[i]
            if char in " \t\r":
                break
            if char in ";|&":
                break
            if char in "'\"":
                quote = char
                j = i + 1
                while j < length:
                    if code[j] == "\\" and quote == '"':
                        j += 2
                        continue
                    if code[j] == quote:
                        break
                    j += 1
                i = j + 1 if j < length else length
                continue
            if char == "\\" and i + 1 < length:
                i += 2
                continue
            if char == "$" and code[i:i + 2] == "$(":
                depth = 0
                j = i + 1
                while j < length:
                    if code[j] == "(":
                        depth += 1
                    elif code[j] == ")":
                        depth -= 1
                        if depth == 0:
                            break
                    j += 1
                i = j + 1 if j < length else length
                continue
            i += 1
        if i == start:
            # 不认识的字符也必须前进一步，否则外层循环原地打转
            i += 1
            continue
        tokens.append(("word", code[start:i]))
    return tokens


def unquote(raw):
    """去掉成对的外层引号，得到用于比较的字面值。"""
    if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in "'\"":
        return raw[1:-1]
    return raw


def literal_of(raw):
    """raw 是运行期无关的字面量则返回其值，否则返回 None。"""
    if raw is None:
        return None
    if len(raw) >= 2 and raw[0] == raw[-1] == "'":
        # 单引号内不做任何展开；内部若还有单引号说明是被截断的拼接写法，保守放弃
        return raw[1:-1] if "'" not in raw[1:-1] else None
    inner = unquote(raw)
    if "$" in inner or "`" in inner:
        return None
    if raw[0] in "'\"" and raw[-1] == raw[0]:
        if "\\" in inner:
            return None
        return inner
    if any(ch in inner for ch in GLOB_CHARS):
        return None
    if inner.startswith("~") or "{" in inner or "}" in inner:
        return None
    return inner


def string_literal(raw):
    """raw 是带引号、无展开的字符串字面量则返回其值，否则返回 None。

    单/双引号都算，但 `$var`、`$(...)`、反引号、转义一律放弃：它们不是
    "写死的人话"。数字（含带引号的 `"0"`）也不算，那是合法 expect。
    """
    if raw is None or len(raw) < 2 or raw[0] not in "'\"" or raw[-1] != raw[0]:
        return None
    value = literal_of(raw)
    if value is None or not value.strip() or INT_RE.match(value):
        return None
    return value


def _scan_single_quoted(code, i):
    """code[i] 是单引号，返回配对单引号之后的下标（没有闭合则到行尾）。"""
    end = code.find("'", i + 1)
    return len(code) if end < 0 else end + 1


def _scan_backtick(code, i):
    """code[i] 是反引号，返回配对反引号之后的下标；`\\`` 转义不结束。"""
    j = i + 1
    length = len(code)
    while j < length:
        if code[j] == "\\":
            j += 2
            continue
        if code[j] == "`":
            return j + 1
        j += 1
    return length


def _scan_command_substitution(code, i):
    """code[i] 是 `$(` 的左括号，返回配对右括号之后的下标。

    `$(...)` 内部重新按 shell 词法处理：单引号、双引号（可再嵌 `$(...)`）、
    反引号、`\\` 转义、`${...}` 都不参与括号配对；只有未加引号的括号计数。
    """
    depth = 0
    j = i
    length = len(code)
    while j < length:
        char = code[j]
        if char == "(":
            depth += 1
            j += 1
        elif char == ")":
            depth -= 1
            j += 1
            if depth == 0:
                return j
        elif char == "'":
            j = _scan_single_quoted(code, j)
        elif char == '"':
            j = _scan_double_quoted(code, j)
        elif char == "\\":
            j += 2
        elif char == "`":
            j = _scan_backtick(code, j)
        elif char == "$" and code[j:j + 2] == "$(":
            j = _scan_command_substitution(code, j + 1)
        elif char == "$" and code[j:j + 2] == "${":
            j = _scan_braced(code, j + 1)
        else:
            j += 1
    return length


def _scan_braced(code, i):
    """code[i] 是 `${` 的花括号，返回配对右花括号之后的下标（支持嵌套与引号）。"""
    depth = 0
    j = i
    length = len(code)
    while j < length:
        char = code[j]
        if char == "{":
            depth += 1
            j += 1
        elif char == "}":
            depth -= 1
            j += 1
            if depth == 0:
                return j
        elif char == "'":
            j = _scan_single_quoted(code, j)
        elif char == '"':
            j = _scan_double_quoted(code, j)
        elif char == "\\":
            j += 2
        elif char == "`":
            j = _scan_backtick(code, j)
        elif char == "$" and code[j:j + 2] == "$(":
            j = _scan_command_substitution(code, j + 1)
        elif char == "$" and code[j:j + 2] == "${":
            j = _scan_braced(code, j + 1)
        else:
            j += 1
    return length


def _scan_double_quoted(code, i):
    """code[i] 是双引号，返回配对双引号之后的下标。

    `$()` / `${}` / 反引号内的内容不按外层引号处理，所以
    `"$(cmd "inner arg")"` 里内层双引号不会提前结束外层实参。
    """
    j = i + 1
    length = len(code)
    while j < length:
        char = code[j]
        if char == "\\":
            j += 2
            continue
        if char == '"':
            return j + 1
        if char == "$" and code[j:j + 2] == "$(":
            j = _scan_command_substitution(code, j + 1)
            continue
        if char == "$" and code[j:j + 2] == "${":
            j = _scan_braced(code, j + 1)
            continue
        if char == "`":
            j = _scan_backtick(code, j)
            continue
        j += 1
    return length


CHECK_ARG_END = "\n;|&()"


def split_check_args(code, start):
    """从 START（CHECK_RESULT 之后）按 shell 词法切出实参原始文本。

    引号、转义、`$(...)` / `${...}` / 反引号都保持在同一实参里；遇到未加引号
    的控制操作符（`;` `|` `&` `(` `)` 或换行）即结束，所以
    `[ -n "${x}" ] || CHECK_RESULT ...` 只取 `CHECK_RESULT` 之后的词。
    """
    args = []
    i = start
    length = len(code)
    word_start = None
    while i < length:
        char = code[i]
        if char in " \t\r":
            if word_start is not None:
                args.append(code[word_start:i])
                word_start = None
            i += 1
            continue
        if char in CHECK_ARG_END:
            if word_start is not None:
                args.append(code[word_start:i])
            return args
        if word_start is None:
            word_start = i
        if char == "'":
            i = _scan_single_quoted(code, i)
        elif char == '"':
            i = _scan_double_quoted(code, i)
        elif char == "\\":
            i += 2
        elif char == "`":
            i = _scan_backtick(code, i)
        elif char == "$" and code[i:i + 2] == "$(":
            i = _scan_command_substitution(code, i + 1)
        elif char == "$" and code[i:i + 2] == "${":
            i = _scan_braced(code, i + 1)
        else:
            i += 1
    if word_start is not None:
        args.append(code[word_start:length])
    return args


def is_positional_forwarding(args):
    """实参是否全是与位置一一对应的裸位置变量（包装函数形态）。"""
    if not args:
        return False
    for index, raw in enumerate(args, 1):
        match = POSITIONAL_ARG_RE.match(unquote(raw))
        if not match:
            return False
        number = match.group(1) or match.group(2)
        if int(number) != index:
            return False
    return True


CHECK_RE = re.compile(r"(?<![\w.])CHECK_RESULT\b")
STAGE_OP = (";", ";;", "&&", "||", "|", "(", ")")
CHECK_PREFIX_OK = ("", ";", "|", "&", "(", "then", "do", "else", "if", "elif", "while", "!")


def split_stages(tokens):
    """按 shell 控制操作符切分简单命令。"""
    stages = []
    current = []
    for kind, raw in tokens:
        if kind == "op" and raw in STAGE_OP:
            if current:
                stages.append(current)
            current = []
            continue
        current.append((kind, raw))
    if current:
        stages.append(current)
    return stages


def has_chain_ops(tokens):
    """语句里是否有管道或命令链（决定它能否作为单个简单命令看待）。"""
    return any(kind == "op" and raw in STAGE_OP for kind, raw in tokens)


def command_word(stage):
    """取一条简单命令的命令名，跳过前置的 ! 和 shell 关键字。"""
    for kind, raw in stage:
        if kind == "op" and raw == "!":
            continue
        if kind == "word":
            return unquote(raw)
        return None
    return None


def grep_info(stage):
    """判断一条简单命令是否是 grep，以及是否被取反 / 带 -v / 带 -c。"""
    info = None
    negated = False
    for kind, raw in stage:
        if kind == "op" and raw == "!":
            negated = True
            continue
        if kind != "word":
            continue
        if info is None:
            if unquote(raw) != "grep":
                return None
            info = {"invert": False, "count": False, "negated": negated}
            continue
        if raw.startswith("--"):
            if raw == "--invert-match":
                info["invert"] = True
            elif raw == "--count":
                info["count"] = True
            continue
        if raw.startswith("-") and len(raw) > 1:
            flags = raw[1:]
            if "v" in flags:
                info["invert"] = True
            if "c" in flags:
                info["count"] = True
    return info


def statement_lines(code_lines, idx):
    """取 idx 所在的逻辑语句的 (start, end)，处理 \\ 与行尾管道续行。"""
    start = idx
    while start > 0:
        prev = start - 1
        while prev >= 0 and not code_lines[prev].strip():
            prev -= 1
        if prev < 0:
            break
        previous = code_lines[prev].rstrip()
        current = code_lines[start].lstrip()
        if previous.endswith(SHELL_CONTINUATION_ENDINGS) or current.startswith(("|", "&&", "||")):
            start = prev
            continue
        break
    end = idx
    while end + 1 < len(code_lines):
        current = code_lines[end].rstrip()
        following = end + 1
        while following < len(code_lines) and not code_lines[following].strip():
            following += 1
        if following >= len(code_lines):
            break
        if current.endswith(SHELL_CONTINUATION_ENDINGS) or code_lines[following].lstrip().startswith(
            ("|", "&&", "||")
        ):
            end = following
            continue
        break
    return start, end


def previous_statement(code_lines, idx):
    """返回 idx 之前紧邻的那条可执行语句的 (start, end)，没有则 None。"""
    end = idx - 1
    while end >= 0 and not code_lines[end].strip():
        end -= 1
    if end < 0:
        return None
    return statement_lines(code_lines, end)


def next_code_line(code_lines, idx):
    for j in range(idx + 1, len(code_lines)):
        if code_lines[j].strip():
            return j
    return None


def statement_text(code_lines, bounds):
    start, end = bounds
    return " ".join(part.strip() for part in code_lines[start:end + 1] if part.strip())


def _invocation_prefix_ok(prefix):
    stripped = prefix.strip()
    if stripped in CHECK_PREFIX_OK:
        return True
    return stripped.endswith((";", "|", "&&", "||", "(", "{"))


def _quote_names(snippet):
    return re.sub(r"\s+", " ", snippet.strip())


def _display_path(path, root):
    """报告里优先显示相对路径；baseline 在别的盘符上时退回绝对路径。"""
    try:
        return os.path.relpath(path, root).replace(os.sep, "/")
    except ValueError:
        return os.path.abspath(path).replace(os.sep, "/")


def _function_spans(code_lines):
    """返回 [(函数名, 起始行下标, 结束行下标)]；花括号按代码行计数。

    用例里的 ${var} 展开成对出现，字符串里的花括号在本仓库同样是配对的，
    所以这里不再做引号解析：误判只会让 FG009 漏报或落在相邻函数，而 FG009
    是 warning，不会因为边界估算错误改变退出码。
    """
    spans = []
    for idx, line in enumerate(code_lines):
        match = FUNC_DEF_RE.match(line)
        if not match:
            continue
        name = match.group(1) or match.group(2)
        depth = 0
        for end in range(idx, len(code_lines)):
            depth += code_lines[end].count("{") - code_lines[end].count("}")
            if depth <= 0:
                spans.append((name, idx, end))
                break
    return spans


def _fg009_fingerprint(rel_path, function, text):
    normalized = " ".join(text.split())
    digest = hashlib.sha1(normalized.encode("utf-8", "replace")).hexdigest()[:8]
    return "FG009:%s:%s:%s" % (rel_path, function, digest)


def _fg010_findings(rel_path, raw_lines):
    """EXECUTE_T 必须恰好出现一次，且这一行是行首赋值。

    mugen.sh 用
        grep -w --fixed-strings EXECUTE_T "${test_case}".* | awk -F '=' '{print $NF}'
    取整个用例的超时。grep 按行输出，注释和 `${EXECUTE_T}` 引用同样命中：
    第二次出现后 time_out 变成多行，`local TIMEOUT=$time_out` 没有加引号，
    赋值时按空白做词分割，后面的 `SLEEP_WAIT $TIMEOUT` 就多收到几个参数。
    实测 `--mode '10000'`、`--mode '['`、`只支持小时(h)` 三种报错都是这一根因：
    超时值被拆成了参数，而不是数字。因此计数按出现次数（grep -o 语义），不是行数。
    报告格式是 `文件:行:内容`，同一行上的多次出现合并为一条并注明次数。
    注释里的提及同样算违规（grep 不看注释），这是有意保留的误报面。
    """
    hits = []
    for idx, line in enumerate(raw_lines):
        for _ in EXECUTE_T_RE.finditer(line):
            hits.append(idx)
    if not hits:
        return []
    total = len(hits)
    first = hits[0]
    # 第一次出现允许是行首赋值；多行出现时，剩下的每一行都是违规。
    first_allowed = EXECUTE_T_ASSIGN_RE.match(raw_lines[first]) is not None
    per_line = {}
    for idx in hits:
        per_line[idx] = per_line.get(idx, 0) + 1
    findings = []
    for idx in sorted(per_line):
        count = per_line[idx]
        if idx == first and first_allowed and (total == 1 or count == 1):
            continue
        if total == 1:
            reason = (
                "the only EXECUTE_T occurrence is not an `EXECUTE_T=` assignment at the "
                "start of the line"
            )
        else:
            reason = (
                "EXECUTE_T occurs %d times in total (first at line %d); mugen.sh greps "
                "every occurrence, so the timeout becomes multi-line" % (total, first + 1)
            )
            if count > 1:
                reason += "; this line alone has %d occurrences" % count
            if idx == first and not first_allowed:
                reason += (
                    "; the first occurrence is not an `EXECUTE_T=` assignment at the "
                    "start of the line"
                )
        findings.append(
            Finding(
                rel_path,
                idx + 1,
                "FG010",
                "%s: %s" % (reason, raw_lines[idx].strip()),
            )
        )
    return findings


def _exit_zero_in_code(code):
    """代码行里是否有 `exit 0`（按要求按命令名 + 字面量参数判断，不误伤字符串）。"""
    for stage in split_stages(tokenize(code)):
        words = [unquote(raw) for kind, raw in stage if kind == "word"]
        if len(words) >= 2 and words[0] == "exit" and words[1] == "0":
            return True
    return False


# FG011 覆盖的函数与各自的判定理由。post_test 只提前结束清理，不改变判定，不纳入。
FG011_FUNCTIONS = ("pre_test", "config_params", "run_test")
FG011_REASON = {
    "pre_test": "mugen records the case as passed even though nothing was tested",
    "config_params": (
        "common_lib.sh calls config_params unconditionally before pre_test/run_test, "
        "so the case is recorded as passed before either of them starts"
    ),
    "run_test": (
        "it only means skip or early success; an early success must use `return 0`"
    ),
}


def _fg011_findings(rel_path, code_lines, raw_lines):
    """pre_test()/config_params()/run_test() 里的 `exit 0`。

    判定只看 shell 词法（_exit_zero_in_code），所以注释、LOG_INFO 文案、echo 出来
    的 fixture、`grep "exit 0"` 的参数都不会命中。post_test 不纳入。
    """
    findings = []
    for function, start, end in _function_spans(code_lines):
        reason = FG011_REASON.get(function)
        if reason is None:
            continue
        for idx in range(start, end + 1):
            if not _exit_zero_in_code(code_lines[idx]):
                continue
            findings.append(
                Finding(
                    rel_path,
                    idx + 1,
                    "FG011",
                    "`exit 0` in %s(): %s; a skip must fail loudly "
                    "(exit 255 + LOG_WARN): %s"
                    % (function, reason, raw_lines[idx].strip()),
                )
            )
    return findings


FG015_DEF_RE = re.compile(
    r"^[ \t]*(?:function[ \t]+)?pre_test[ \t]*\([ \t]*\)[ \t]*\{?[ \t]*$"
)
FG015_HEREDOC_RE = re.compile(
    r"<<(?P<dash>-?)[ \t]*(?P<quote>['\"]?)(?P<delim>[A-Za-z_][A-Za-z0-9_]*)(?P=quote)"
)
FG015_MESSAGE = "pre_test exits 0 unconditionally"


def _fg015_word_events(raw_lines, start):
    """从 start 行起做最小 shell 词法，返回 [(kind, value, line_index)]。

    kind 为 word / op / eof。注释、单/双引号字符串、here-doc 正文、反引号命令替换
    内部的内容不会变成 word；`(` `)` `{` `}` 变成 op，供调用者算括号深度。
    here-doc 正文整行丢弃，终止标记行也不产生事件。
    """
    events = []
    word = []
    word_line = [None]
    pending_heredocs = []
    active_heredocs = []
    quote_char = None

    def flush():
        if word:
            events.append(("word", "".join(word), word_line[0]))
            del word[:]
            word_line[0] = None

    line_idx = start
    while line_idx < len(raw_lines):
        line = raw_lines[line_idx]
        if active_heredocs:
            delimiter, strip_tabs = active_heredocs[0]
            probe = line.lstrip("\t") if strip_tabs else line
            if probe.strip() == delimiter:
                active_heredocs.pop(0)
            line_idx += 1
            continue
        i = 0
        length = len(line)
        while i < length:
            char = line[i]
            if quote_char is not None:
                if quote_char == '"' and char == "\\":
                    i += 2
                    continue
                if char == quote_char:
                    quote_char = None
                i += 1
                continue
            if char == "\\" and i + 1 < length:
                if word_line[0] is None:
                    word_line[0] = line_idx
                word.append(line[i + 1])
                i += 2
                continue
            if char in "'\"":
                quote_char = char
                i += 1
                continue
            if char == "`":
                close = line.find("`", i + 1)
                i = length if close == -1 else close + 1
                continue
            if char == "#" and not word and (i == 0 or line[i - 1] in " \t;|&("):
                break
            if char in " \t\r":
                flush()
                i += 1
                continue
            if char == "<" and line[i:i + 2] == "<<" and line[i:i + 3] != "<<<":
                match = FG015_HEREDOC_RE.match(line, i)
                if match:
                    pending_heredocs.append((match.group("delim"), bool(match.group("dash"))))
                    i = match.end()
                    continue
            if char in "();|&{}<>":
                flush()
                if char == ";" and line[i:i + 2] == ";;":
                    events.append(("op", ";;", line_idx))
                    i += 2
                    continue
                if char in "&|" and line[i:i + 2] == char * 2:
                    events.append(("op", char * 2, line_idx))
                    i += 2
                    continue
                events.append(("op", char, line_idx))
                i += 1
                continue
            if word_line[0] is None:
                word_line[0] = line_idx
            word.append(char)
            i += 1
        flush()
        events.append(("op", "\n", line_idx))
        line_idx += 1
        if pending_heredocs:
            active_heredocs.extend(pending_heredocs)
            del pending_heredocs[:]
    events.append(("eof", "", len(raw_lines) - 1))
    return events


def _fg015_body_hits(raw_lines, def_idx):
    """返回 pre_test 体内顶层裸 `exit 0` 的行下标。"""
    hits = []
    brace = 0
    paren = 0
    if_depth = 0
    in_body = False
    command = []

    def close_command():
        nonlocal if_depth
        if not command:
            return
        first = command[0][0]
        if first == "if":
            if_depth += 1
        elif first == "fi":
            if_depth = max(if_depth - 1, 0)
        elif (
            first == "exit"
            and len(command) == 2
            and command[1][0] == "0"
            and in_body
            and paren == 0
            and brace == 1
            and if_depth == 0
        ):
            hits.append(command[0][1])
        del command[:]

    for kind, value, line_idx in _fg015_word_events(raw_lines, def_idx):
        if kind == "eof":
            close_command()
            break
        if kind == "word":
            if value in ("then", "else", "do"):
                close_command()
                continue
            command.append((value, line_idx))
            continue
        if value in (";", ";;", "\n", "&", "&&", "|", "||"):
            close_command()
            continue
        if value == "(":
            close_command()
            paren += 1
            continue
        if value == ")":
            close_command()
            paren = max(paren - 1, 0)
            continue
        if value == "{":
            close_command()
            brace += 1
            in_body = in_body or brace == 1
            continue
        if value == "}":
            close_command()
            brace = max(brace - 1, 0)
            if in_body and brace == 0:
                break
            continue
        # `<` `>` 重定向只结束当前简单命令，不计深度
        close_command()
    return hits


def _fg015_findings(rel_path, raw_lines):
    """pre_test() 顶层的裸 `exit 0`：无条件把用例记成 passed。

    与 FG011 的区别：FG011 不区分条件，只要 pre_test 里出现 `exit 0` 就报；
    FG015 只报括号深度 0、不在 `if/elif/else` 分支里的裸命令。
    """
    findings = []
    for def_idx, line in enumerate(raw_lines):
        if not FG015_DEF_RE.match(line):
            continue
        for line_idx in _fg015_body_hits(raw_lines, def_idx):
            findings.append(Finding(rel_path, line_idx + 1, "FG015", FG015_MESSAGE))
    return findings


def _fg009_findings(rel_path, code_lines):
    """「已消失」断言与同一函数内先于它的释放/删除动作。"""
    findings = []
    for function, start, end in _function_spans(code_lines):
        for idx in range(start, end + 1):
            code = code_lines[idx]
            if not code.strip():
                continue
            bounds = statement_lines(code_lines, idx)
            if bounds[0] != idx:
                continue
            text = statement_text(code_lines, bounds)
            following = next_code_line(code_lines, bounds[1])
            if following is not None and following <= end and CHECK_RE.match(code_lines[following].lstrip()):
                # 判据常写成 `! grep ...` / `test -z ...`，短语在紧随其后的失败信息里
                text = "%s %s" % (text, statement_text(code_lines, statement_lines(code_lines, following)))
            if not _is_pass_criterion(code_lines, idx, code):
                continue
            for phrase, label, action, action_re, needs_object in FG009_MARKER_ACTIONS:
                if not phrase.search(text):
                    continue
                preceding = "\n".join(code_lines[start:idx])
                objects = FG009_OBJECT_RE.findall(text)
                matched = None
                for before in preceding.splitlines():
                    if not action_re.search(before):
                        continue
                    if needs_object and not any(obj in before for obj in objects):
                        continue
                    matched = before
                    break
                if matched:
                    break
                findings.append(
                    Finding(
                        rel_path,
                        idx + 1,
                        "FG009",
                        "`%s` is asserted gone, but function `%s` runs no %s on the same "
                        "object before this statement, so it can only pass if something "
                        "else did the work; move the assertion after the action: %s"
                        % (label, function, action, _quote_names(text)),
                        fingerprint=_fg009_fingerprint(rel_path, function, text),
                    )
                )
                break
    return findings


def analyze_file(rel_path, content):
    """扫描一个脚本，返回 Finding 列表。"""
    raw_lines = content.splitlines()
    code_lines = [strip_comment(line) for line in raw_lines]
    findings = []

    # FG007 是文件级判定：先算出该文件是否存在 grep 正对照。
    # 正对照允许出现在 $(...) 里（例如 `cnt=$(rpm -qa | grep -c ...)` 后再做数值断言），
    # 所以这里按文本扫描，而不是只看顶层简单命令。
    has_positive_grep = any(_line_has_positive_grep(code) for code in code_lines)

    for idx, code in enumerate(code_lines):
        match = CHECK_RE.search(code)
        if not match:
            continue
        if not _invocation_prefix_ok(code[:match.start()]):
            continue
        line_no = idx + 1

        segment_start = code.rfind(";", 0, match.start()) + 1
        segment = code[segment_start:]
        # 实参必须从 CHECK_RESULT 这个词之后按 shell 词法单独切，不能复用
        # tokenize 的结果：tokenize 的词扫描在“双引号里再嵌 $(... "...")”时
        # 会被内层引号提前截断，也会把 `|| CHECK_RESULT` 前面的词算进来。
        tokens = tokenize(segment)
        args = split_check_args(segment, match.end() - segment_start)

        findings.extend(_check_rules(rel_path, line_no, code_lines, idx, code, tokens, args))

    # FG007：负向 grep 被当作通过判据，且同文件没有 grep 正对照
    if not has_positive_grep:
        for idx, code in enumerate(code_lines):
            if not code.strip():
                continue
            negative = False
            for stage in split_stages(tokenize(code)):
                info = grep_info(stage)
                if info is None:
                    continue
                if info["negated"] or info["invert"]:
                    negative = True
                if info["count"] and _grep_count_compared_to_zero(code):
                    negative = True
                if negative:
                    break
            if not negative or not _is_pass_criterion(code_lines, idx, code):
                continue
            findings.append(
                Finding(
                    rel_path,
                    idx + 1,
                    "FG007",
                    "negative grep is the pass criterion and this file has no positive grep control: %s"
                    % _quote_names(code),
                )
            )

    # FG009：「已消失」类断言（warning，走 baseline 棘轮）
    findings.extend(_fg009_findings(rel_path, code_lines))
    # FG010 / FG011：超时变量与 pre_test 的跳过语义（error）
    findings.extend(_fg010_findings(rel_path, raw_lines))
    findings.extend(_fg011_findings(rel_path, code_lines, raw_lines))
    findings.extend(_fg015_findings(rel_path, raw_lines))
    return findings


def fg014_findings(pairs, exemptions=FG014_EXEMPTIONS):
    """FG014：恒通过形态 —— actual/expect 都是字面整数且相等，mode 为 0 或缺省。

    这个形态在 common_lib.sh 里是 `test "$actual"x != "$expect"x`：
    actual 与 expect 写死且相等 ⇒ 比较恒不成立 ⇒ 断言永远不会失败，
    与运行期彻底无关（没说 mode=1 时相反：那时相等才失败，`0 0 1` 是"故意恒红"，
    属设计意图，不判；`1 0 0` / `124 0 0` 同理是"期望失败"，也不判）。

    只看源码，不看 `bash -x` 日志：日志里 `CHECK_RESULT $? 0 1` 展开后长得跟
    `CHECK_RESULT 1 0 1` 一模一样，用它反推必然误伤合法写法。
    exemptions 是站点级豁免：(rel_path, 该行 strip 后原文)；逐字相等才放过，
    行号变化（前面加注释、改缩进）不影响豁免，文案变化则重新判红。
    """
    exempt = set((path, text) for path, text, _reason in exemptions)
    findings = []
    for rel_path, content in pairs:
        for idx, raw in enumerate(content.splitlines()):
            line = raw.rstrip("\r")
            code = strip_comment(line)
            match = CHECK_RE.search(code)
            if not match:
                continue
            if not _invocation_prefix_ok(code[:match.start()]):
                continue
            args = split_check_args(code, match.end())
            if len(args) < 2:
                continue
            actual = literal_of(args[0])
            expect = literal_of(args[1])
            if actual is None or expect is None:
                continue
            if not (INT_RE.match(actual.strip()) and INT_RE.match(expect.strip())):
                continue
            if actual.strip() != expect.strip():
                continue
            # 第三参（mode）：缺省即 ${3-0}=0；显式写别的值就不属于恒通过形态
            if len(args) > 2:
                mode_literal = literal_of(args[2])
                if mode_literal is None or mode_literal.strip() != "0":
                    continue
            text = line.strip()
            if (rel_path, text) in exempt:
                continue
            findings.append(
                Finding(
                    rel_path,
                    idx + 1,
                    "FG014",
                    "actual and expect are both the literal %s and mode is 0, so "
                    "`test \"$actual\"x != \"$expect\"x` is constantly false and the "
                    "assertion can never fail: %s"
                    % (actual.strip(), _quote_names(code)),
                    # 内容指纹：行号漂移不移动记账位置，文案变了才变
                    fingerprint="FG014:%s:%s" % (rel_path, text),
                )
            )
    return findings


def _line_grep_usage(code):
    """逐条 grep 调用返回 (negated, invert, count)，能下探到 $(...) 内部。"""
    for match in re.finditer(r"(?<![A-Za-z0-9_])!?\s*grep\b([^|;)]*)", code):
        matched = match.group(0)
        negated = matched.lstrip().startswith("!")
        flags = match.group(1)
        invert = "--invert-match" in flags or re.search(r"(?:^|\s)-[A-Za-z]*v", flags) is not None
        count = "--count" in flags or re.search(r"(?:^|\s)-[A-Za-z]*c", flags) is not None
        yield negated, invert, count


def _line_has_positive_grep(code):
    for negated, invert, count in _line_grep_usage(code):
        if negated or invert:
            continue
        if count and _grep_count_compared_to_zero(code):
            continue
        return True
    return False


def _grep_count_compared_to_zero(code):
    if "grep" not in code:
        return False
    if not re.search(r"(?:-eq|==|=)\s*[\"']?0\b", code):
        return False
    return re.search(r"\bgrep\b[^|);]*\s-[A-Za-z]*c", code) is not None


def _is_pass_criterion(code_lines, idx, code):
    stripped = code.strip()
    if re.match(r"^(?:if|elif|while|until)\b", stripped):
        return True
    following = next_code_line(code_lines, idx)
    if following is None:
        return False
    return CHECK_RE.match(code_lines[following].lstrip()) is not None


def _check_rules(rel_path, line_no, code_lines, idx, code, tokens, args):
    findings = []
    arg_count = len(args)
    actual = args[0] if arg_count > 0 else None
    expect = args[1] if arg_count > 1 else None
    mode = args[2] if arg_count > 2 else None

    # FG005: `CHECK_RESULT ... || true` / `|| :` 把失败吞掉
    for pos, (kind, raw) in enumerate(tokens):
        if kind != "op" or raw != "||":
            continue
        following = tokens[pos + 1] if pos + 1 < len(tokens) else None
        if following and following[0] == "word" and unquote(following[1]) in ("true", ":"):
            findings.append(
                Finding(
                    rel_path,
                    line_no,
                    "FG005",
                    "failure is swallowed by `|| %s`: %s" % (unquote(following[1]), _quote_names(code)),
                )
            )
            break

    # 包装函数 `CHECK_RESULT "$1" "$2" "$3" "$4"`：判据由调用者决定，
    # 静态无法判定，整条跳过（FG008/FG012/FG001/FG002 都不适用）。
    if is_positional_forwarding(args):
        return findings

    # FG008: 0 个参数，或第 3 个位置存在且非整数字面量 -> 断言真失效
    mode_literal = "0"
    mode_is_int = True
    if arg_count >= 3:
        mode_literal = literal_of(mode)
        if mode_literal is None or not INT_RE.match(mode_literal):
            mode_is_int = False

    fg008_reasons = []
    non_integer_mode = (
        "mode %s is not an integer: `[ \"$mode\" -eq 0 ]` errors out (rc 2), the else branch is taken "
        "and `test actual == expect` decides failure, so the intended comparison never runs" % mode
    )
    if arg_count == 0:
        fg008_reasons.append(
            "no arguments: common_lib.sh takes the `[ -z \"$*\" ]` branch and records "
            "`Missing parameter error code`"
        )
    elif arg_count >= 3 and not mode_is_int:
        if arg_count == 3:
            fg008_reasons.append(
                "only 3 arguments: the failure message landed in the mode slot (%s), so %s"
                % (_quote_names(mode), non_integer_mode)
            )
        else:
            fg008_reasons.append(
                "the mode slot (%s) holds a non-integer, so %s"
                % (_quote_names(mode), non_integer_mode)
            )

    if fg008_reasons:
        findings.append(
            Finding(
                rel_path,
                line_no,
                "FG008",
                "%s; the assertion cannot run as intended: %s"
                % ("; ".join(fg008_reasons), _quote_names(code)),
            )
        )

    # FG012: 1/2 个参数或 3 个参数且 mode 是整数 -> common_lib.sh 用缺省值
    # （expect_result=${2-0}, mode=${3-0}）照常比较，只是失败时没有文字。
    # 只报 warning，不进 gating/baseline。
    if 0 < arg_count <= 3 and mode_is_int:
        findings.append(
            Finding(
                rel_path,
                line_no,
                "FG012",
                "only %d argument(s): the failure message is missing, failures are "
                "recorded without a diagnostic: %s" % (arg_count, _quote_names(code)),
            )
        )

    # FG013: 收窄到 FG008 命中（mode 位非整数）且 expect 是引号内字符串字面量。
    # 此时 else 分支的 `test "$actual"x == "$expect"x` 对数值型 actual 永不成立，
    # 断言恒真。这是充分条件、不是充要条件；actual 也是字符串的合法比较不在
    # 覆盖范围内，也不需要覆盖。只报 warning、不进 gating/baseline。
    expect_string = string_literal(expect)
    if fg008_reasons and expect_string is not None:
        findings.append(
            Finding(
                rel_path,
                line_no,
                "FG013",
                "mode slot is not an integer (FG008) and expect holds the quoted string "
                "literal %s; the else-branch comparison `test \"$actual\"x == "
                "\"$expect\"x` never holds for a numeric actual, so the assertion always "
                "passes (sufficient condition, not necessary): %s"
                % (_quote_names(expect), _quote_names(code)),
            )
        )

    # FG001 / FG002: 仅当 actual 与 expect 均为字面量、且 mode 是整数字面量时，
    # 比较结果才与运行期无关
    if mode_is_int and actual is not None and expect is not None:
        actual_literal = literal_of(actual)
        expect_literal = literal_of(expect)
        if actual_literal is not None and expect_literal is not None:
            equal = actual_literal == expect_literal
            mode_value = int(mode_literal)
            always_pass = equal if mode_value == 0 else not equal
            if always_pass:
                findings.append(
                    Finding(
                        rel_path,
                        line_no,
                        "FG001",
                        "comparison is always true (actual=%s expect=%s mode=%s), the assertion can never "
                        "fail: %s"
                        % (actual_literal, expect_literal, mode_value, _quote_names(code)),
                    )
                )
            else:
                findings.append(
                    Finding(
                        rel_path,
                        line_no,
                        "FG002",
                        "comparison is always false (actual=%s expect=%s mode=%s), the assertion always "
                        "records a failure: %s"
                        % (actual_literal, expect_literal, mode_value, _quote_names(code)),
                    )
                )

    if actual is None or unquote(actual) != "$?":
        return findings

    # FG003 / FG004 只看“紧邻上文那条可执行语句”
    segment_start = code.rfind(";", 0, code.find("CHECK_RESULT")) + 1
    previous_tokens = None
    if segment_start > 0:
        previous_tokens = tokenize(code[:segment_start])
    else:
        bounds = previous_statement(code_lines, idx)
        if bounds is not None:
            previous_tokens = tokenize(statement_text(code_lines, bounds))

    if not previous_tokens:
        return findings
    stages = split_stages(previous_tokens)
    if len(stages) != 1 or has_chain_ops(previous_tokens):
        # 管道/命令链的 $? 是末段命令的返回值，属于正常写法
        return findings

    words = [raw for kind, raw in stages[0] if kind == "word"]
    negated = any(kind == "op" and raw == "!" for kind, raw in stages[0])
    previous_text = " ".join(unquote(word) for word in words)
    if not words or negated:
        return findings

    command = unquote(words[0])
    if command in VACUOUS_COMMANDS:
        findings.append(
            Finding(
                rel_path,
                line_no,
                "FG003",
                "`$?` is read after `%s`, which always returns 0, so the assertion is vacuous: %s"
                % (_quote_names(previous_text), _quote_names(code)),
            )
        )
    elif ASSIGN_RC_RE.match(re.sub(r"\s+", " ", previous_text)):
        findings.append(
            Finding(
                rel_path,
                line_no,
                "FG004",
                "`$?` was already consumed by `%s`; the value seen here is the assignment's status: %s"
                % (_quote_names(previous_text), _quote_names(code)),
            )
        )
    return findings


def run_git(root, git_args):
    """执行 git 命令，失败时直接以退出码 2 结束（扫描器自身出错，不能装成通过）。"""
    try:
        result = subprocess.run(
            ["git", "-C", root] + git_args,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
    except OSError as exc:
        sys.stderr.write("ERROR cannot run git: %s\n" % exc)
        raise SystemExit(2)
    if result.returncode != 0:
        sys.stderr.write(
            "ERROR git %s failed (exit %d): %s\n"
            % (" ".join(git_args), result.returncode, result.stderr.decode("utf-8", "replace").strip())
        )
        raise SystemExit(2)
    return result.stdout.decode("utf-8", "replace")


def list_worktree_files(root, targets=(TARGET_DIR,)):
    paths = []
    for target in targets:
        base = os.path.join(root, target)
        if not os.path.isdir(base):
            continue
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames.sort()
            for name in filenames:
                if name.endswith(SCRIPT_SUFFIX):
                    full = os.path.join(dirpath, name)
                    paths.append(os.path.relpath(full, root).replace(os.sep, "/"))
    return sorted(paths)


def read_rev_tree(root, rev, targets=(TARGET_DIR,)):
    """一次性取出某个 revision 的 testcases 树，返回 [(rel_path, content)]。

    逐文件 `git show rev:path` 在 3000+ 文件的旧树上要几千次进程，
    这里改成单次 `git archive` + tarfile 解包，只读不落盘。
    """
    result = subprocess.run(
        ["git", "-C", root, "archive", "--format=tar", rev, "--"] + list(targets),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if result.returncode != 0:
        sys.stderr.write(
            "ERROR git archive %s failed (exit %d): %s\n"
            % (rev, result.returncode, result.stderr.decode("utf-8", "replace").strip())
        )
        raise SystemExit(2)
    pairs = []
    with tarfile.open(fileobj=io.BytesIO(result.stdout), mode="r:") as archive:
        for member in archive.getmembers():
            if not member.isfile() or not member.name.endswith(SCRIPT_SUFFIX):
                continue
            handle = archive.extractfile(member)
            if handle is None:
                continue
            pairs.append((member.name, handle.read().decode("utf-8", "replace")))
    pairs.sort(key=lambda item: item[0])
    return pairs


def read_worktree_file(root, rel_path):
    with open(os.path.join(root, rel_path), "r", encoding="utf-8", errors="replace") as handle:
        return handle.read()





def scan_files(pairs):
    """pairs 为 (rel_path, content) 序列，返回 (findings, check_result_calls)。"""
    findings = []
    calls = 0
    for rel_path, content in pairs:
        calls += len(CHECK_RE.findall(content))
        findings.extend(analyze_file(rel_path, content))
    findings.sort(key=lambda item: (item.path, item.line, item.rule))
    return findings, calls


def parse_diff_added(output, added, deleted_prefix=None):
    """解析 `git diff -U0` 输出，记录新文件侧新增/改动的行号。"""
    path = None
    for line in output.splitlines():
        if line.startswith("+++ "):
            marker = line[4:].strip()
            path = marker[2:] if marker.startswith("b/") else None
            if deleted_prefix is not None and path is not None and not path.startswith(deleted_prefix):
                path = None
            continue
        if not line.startswith("@@") or path is None:
            continue
        hunk = re.search(r"\+(\d+)(?:,(\d+))?", line)
        if not hunk:
            continue
        start = int(hunk.group(1))
        count = int(hunk.group(2)) if hunk.group(2) is not None else 1
        for line_no in range(start, start + count):
            added.add((path, line_no))


def collect_diff_added(root, diff_base):
    """收集 `--diff-base` 下判为“新增”的 (path, line)：REF...HEAD 与工作树未提交改动。"""
    added = set()
    parse_diff_added(
        run_git(root, ["diff", "-U0", "--no-color", "%s...HEAD" % diff_base]), added
    )
    parse_diff_added(run_git(root, ["diff", "-U0", "--no-color", "HEAD"]), added)
    untracked = run_git(root, ["ls-files", "--others", "--exclude-standard"]).splitlines()
    scan_prefixes = tuple(one + "/" for one in FG014_TARGET_DIRS)
    for rel_path in untracked:
        if not rel_path.startswith(scan_prefixes) or not rel_path.endswith(SCRIPT_SUFFIX):
            continue
        with open(os.path.join(root, rel_path), "r", encoding="utf-8", errors="replace") as handle:
            for line_no, _ in enumerate(handle, 1):
                added.add((rel_path, line_no))
    return added


def normalize_fragment(line):
    """片段归一化：去首尾空白、压缩内部空白。"""
    return " ".join(line.split())


def fragment_sha12(line):
    return hashlib.sha1(normalize_fragment(line).encode("utf-8")).hexdigest()[:12]


def build_line_map(pairs):
    line_map = {}
    for rel_path, content in pairs:
        if rel_path not in line_map:
            line_map[rel_path] = content.splitlines()
    return line_map


def apply_anchor_keys(findings, line_map):
    """给非指纹规则挂片段锚：<path>:<RULE>:<sha1_12>:#<k>。

    k 是该 (path, RULE, sha1_12) 在文件内按行号升序的第 k 次出现（从 1 起）。
    返回按 (path, rule, sha1_12) 计的出现次数，供迁移做 k_max/n 校验。
    """
    counters = {}
    group_counts = {}
    for item in sorted(findings, key=lambda one: (one.path, one.line, one.rule)):
        if item.fingerprint:
            continue
        lines = line_map.get(item.path)
        if not lines or item.line < 1 or item.line > len(lines):
            item.anchor = "%s:%s:%s:#%d" % (item.path, item.rule, "0" * 12, 1)
            continue
        sha = fragment_sha12(lines[item.line - 1])
        group = (item.path, item.rule, sha)
        counters[group] = counters.get(group, 0) + 1
        group_counts[group] = counters[group]
        item.anchor = "%s:%s:%s:#%d" % (item.path, item.rule, sha, counters[group])
    return group_counts


BASELINE_OLD_RE = re.compile(r"^(?P<path>.+):(?P<line>\d+):(?P<rule>FG\d+)$")
BASELINE_NEW_RE = re.compile(
    r"^(?P<path>.+):(?P<rule>FG\d+):(?P<sha>[0-9a-f]{12}):#(?P<k>\d+)$"
)
BASELINE_COMMIT_RE = re.compile(r"^#\s*commit:\s*([0-9a-fA-F]+)\s*$")
BASELINE_HEADER = (
    "# generated by: python3 .github/scripts/check_false_green.py --regen-baseline %s",
    "# commit: %s",
    "# format: path:RULE:sha1_12:#k for errors (snippet anchor), "
    "FG009:<path>:<function>:<sha1-8> for warning debt",
    "# (a hit is skipped; delete lines as the debt is fixed)",
)


def classify_baseline_entry(entry):
    """('fg009', entry) / ('old', match) / ('new', match) / None。"""
    if entry.startswith("FG009:"):
        return "fg009", entry
    match = BASELINE_NEW_RE.match(entry)
    if match:
        return "new", match
    match = BASELINE_OLD_RE.match(entry)
    if match:
        return "old", match
    return None


def read_baseline_meta(target):
    """返回 (comments, commit, entries)。"""
    comments = []
    commit = None
    entries = []
    with open(target, "r", encoding="utf-8", errors="replace") as handle:
        for raw in handle:
            stripped = raw.strip()
            if not stripped:
                continue
            if stripped.startswith("#"):
                comments.append(stripped)
                match = BASELINE_COMMIT_RE.match(stripped)
                if match and commit is None:
                    commit = match.group(1)
                continue
            entries.append(stripped)
    return comments, commit, entries


def _rev_file_lines(root, rev, rel_path, cache):
    if rel_path not in cache:
        result = subprocess.run(
            ["git", "-C", root, "show", "%s:%s" % (rev, rel_path)],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        if result.returncode != 0:
            cache[rel_path] = None
        else:
            cache[rel_path] = result.stdout.decode("utf-8", "replace").splitlines()
    return cache[rel_path]


def resolve_old_entries(root, rev, old_matches):
    """旧行号锚 -> (resolved[(path, rule, sha12, line)], unresolvable[entry])。"""
    cache = {}
    resolved = []
    unresolvable = []
    for match in old_matches:
        path = match.group("path")
        number = int(match.group("line"))
        lines = _rev_file_lines(root, rev, path, cache)
        if lines is None or number < 1 or number > len(lines):
            unresolvable.append(match.group(0))
            continue
        normalized = normalize_fragment(lines[number - 1])
        resolved.append(
            (path, match.group("rule"), fragment_sha12(lines[number - 1]), number, normalized)
        )
    return resolved, unresolvable


def _group_resolved(resolved):
    groups = {}
    for path, rule, sha, number, text in resolved:
        groups.setdefault((path, rule, sha), []).append((number, text))
    return groups


def load_baseline(path, root):
    """读基线：新片段锚原样接受，旧行号锚按基线 commit 的原文换算。"""
    _comments, commit, entries = read_baseline_meta(path)
    keys = set()
    old_matches = []
    for entry in entries:
        kind = classify_baseline_entry(entry)
        if kind is None:
            continue
        if kind[0] == "old":
            old_matches.append(kind[1])
        else:
            keys.add(entry)
    if old_matches:
        resolved, _unresolvable = resolve_old_entries(root, commit or "HEAD", old_matches)
        for (path, rule, sha), numbers in _group_resolved(resolved).items():
            for rank in range(1, len(numbers) + 1):
                keys.add("%s:%s:%s:#%d" % (path, rule, sha, rank))
    return keys


def _write_baseline_file(target, commit, entries):
    lines = [
        BASELINE_HEADER[0] % target,
        BASELINE_HEADER[1] % commit,
        BASELINE_HEADER[2],
        BASELINE_HEADER[3],
    ]
    lines.extend(sorted(entries))
    with open(target, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")


def _scan_for_baseline(root, rev, pairs):
    """扫描并挂锚；返回 (findings, line_map, group_counts)。"""
    findings, _ = scan_files(pairs)
    targets = FG014_TARGET_DIRS
    if rev:
        fg014_pairs = read_rev_tree(root, rev, targets)
    else:
        fg014_pairs = [
            (path, read_worktree_file(root, path))
            for path in list_worktree_files(root, targets)
        ]
    findings.extend(fg014_findings(fg014_pairs))
    findings.sort(key=lambda item: (item.path, item.line, item.rule))
    line_map = build_line_map(list(pairs) + list(fg014_pairs))
    group_counts = apply_anchor_keys(findings, line_map)
    return findings, line_map, group_counts


def plan_migration(groups, group_counts):
    """返回 (可写回的新条目, 需人工复核的组, 已消失的组)。

    - k_max == n：按 #k 配对写回。
    - n == 0：锚指向的片段已不存在，是明确的收紧，走 STALE（逐条打印后丢弃）。
    - k_max != n 且 n > 0：位移/新增导致歧义，走 REANCHOR-NEEDS-REVIEW。
    """
    writes = []
    review = []
    stale = []
    for (path, rule, sha), entries in sorted(groups.items()):
        k_max = len(entries)
        current = group_counts.get((path, rule, sha), 0)
        if current == 0:
            stale.append(((path, rule, sha), k_max, sorted(entries)))
            continue
        if k_max != current:
            review.append(((path, rule, sha), k_max, current, sorted(entries)))
            continue
        for rank in range(1, k_max + 1):
            writes.append("%s:%s:%s:#%d" % (path, rule, sha, rank))
    return writes, review, stale


def print_migration_review(review):
    for (path, rule, sha), k_max, current, entries in review:
        print(
            "REANCHOR-NEEDS-REVIEW %s:%s:%s k_max=%d current=%d"
            % (path, rule, sha, k_max, current)
        )
        for number, _text in entries:
            print("  old %s:%d:%s" % (path, number, rule))


def print_migration_stale(stale):
    for (path, rule, sha), k_max, entries in stale:
        for _number, text in entries:
            print(
                "STALE %s:%s:%s#%d old-line=%s"
                % (path, rule, sha, k_max, text)
            )


# 计数只认 strip 后行首的关键字；`# CHECK_RESULT ...` 这类注释不算。
STALE_ASSERT_RE = re.compile(r"^(CHECK_RESULT|CASE_RESULT)\b")
STALE_REPLACEMENT_RE = re.compile(
    r"^(CHECK_RESULT|CASE_RESULT|LOG_INFO|LOG_WARN|LOG_ERROR)\b"
)


def stale_deletion_forms(root, base, rel_path, cache):
    """STALE 条目是不是"删代码绕过门禁"。

    返回 (forms, minus, plus, worst_removed_assert, worst_added_repl)：
      S1 文件整体删除；S2 该 path 净删除（-行 > +行）；
      S3 某个 hunk 里删掉的断言行数 > 加回来的断言/日志行数。
    一律用 `git diff -U0` 切 hunk：带上下文行会把相邻而无关的改动并进
    同一个 hunk，计数互相抵消后 S3 就失效了。
    """
    if rel_path in cache:
        return cache[rel_path]
    forms = []
    deleted = run_git(
        root,
        ["diff", "--diff-filter=D", "--name-only", "%s..HEAD" % base, "--", rel_path],
    ).splitlines()
    if rel_path in deleted:
        forms.append("S1")
    diff = run_git(
        root, ["diff", "-U0", "--no-color", "%s..HEAD" % base, "--", rel_path]
    )
    minus = 0
    plus = 0
    removed_assert = 0
    added_repl = 0
    hunk_s3 = False
    worst = (0, 0)

    def flush_hunk():
        nonlocal hunk_s3, worst
        # worst 记录 removed_assert 最大的 hunk，供输出/自测核对原始计数。
        if removed_assert > worst[0] or (
            removed_assert == worst[0] and added_repl > worst[1]
        ):
            worst = (removed_assert, added_repl)
        if removed_assert > added_repl:
            hunk_s3 = True

    for line in diff.splitlines():
        if line.startswith("@@"):
            flush_hunk()
            removed_assert = 0
            added_repl = 0
            continue
        if line.startswith("---") or line.startswith("+++"):
            continue
        if line.startswith("-"):
            minus += 1
            if STALE_ASSERT_RE.match(line[1:].strip()):
                removed_assert += 1
            continue
        if line.startswith("+"):
            plus += 1
            if STALE_REPLACEMENT_RE.match(line[1:].strip()):
                added_repl += 1
    flush_hunk()
    if minus > plus:
        forms.append("S2")
    if hunk_s3:
        forms.append("S3")
    cache[rel_path] = (forms, minus, plus, worst[0], worst[1])
    return cache[rel_path]


def migrate_baseline(root, target):
    """旧行号锚 -> 片段锚。k_max 与当前 HEAD 出现次数不一致的整组不写回。"""
    _comments, commit, entries = read_baseline_meta(target)
    preserved = set()
    old_matches = []
    for entry in entries:
        kind = classify_baseline_entry(entry)
        if kind is None:
            continue
        if kind[0] == "old":
            old_matches.append(kind[1])
        else:
            preserved.add(entry)
    if not old_matches:
        print("migrated=0 groups=0 stale=0 suspect=0 needs-review=0 unresolvable=0")
        return 0

    pairs = read_rev_tree(root, "HEAD")
    findings, _line_map, group_counts = _scan_for_baseline(root, "HEAD", pairs)
    resolved, unresolvable = resolve_old_entries(root, commit or "HEAD", old_matches)
    groups = _group_resolved(resolved)
    writes, review, stale = plan_migration(groups, group_counts)
    print_migration_review(review)
    base = commit or "HEAD"
    forms_cache = {}
    stale_entries = []
    suspects = []
    for (path, rule, _sha), k_max, entries in stale:
        forms, minus, plus, worst_removed, worst_added = stale_deletion_forms(
            root, base, path, forms_cache
        )
        if forms:
            for number, _text in entries:
                suspects.append(
                    (path, number, rule, forms, minus, plus, worst_removed, worst_added)
                )
        else:
            stale_entries.append(((path, rule, _sha), k_max, entries))
    print_migration_stale(stale_entries)
    for path, number, rule, forms, minus, plus, worst_removed, worst_added in suspects:
        print(
            "STALE-DELETION-SUSPECT %s:%d:%s forms=%s path-diff=-%d/+%d "
            "worst-hunk(-assert/+repl)=-%d/+%d"
            % (
                path,
                number,
                rule,
                ",".join(forms),
                minus,
                plus,
                worst_removed,
                worst_added,
            )
        )
    preserved.update(writes)
    migrated = len(writes)
    for entry in unresolvable:
        print("UNRESOLVABLE %s" % entry)
    if not suspects:
        _write_baseline_file(target, base, preserved)
    print(
        "migrated=%d groups=%d stale=%d suspect=%d needs-review=%d unresolvable=%d"
        % (
            migrated,
            len(groups),
            sum(len(entries) for _g, _k, entries in stale_entries),
            len(suspects),
            len(review),
            len(unresolvable),
        )
    )
    return 1 if suspects or review or unresolvable else 0


def regen_result(additions, removals, allow_new):
    if additions and not allow_new:
        return "diff"
    if additions:
        return "updated"
    return "tightened"


def gate_and_write(target, commit, old_entries, gating, line_map, allow_new):
    """regen 闸：默认只报差异；N==0 直接收紧；--allow-new 才写入新增。"""
    new_entries = set(item.key for item in gating)
    additions = [item for item in gating if item.key not in old_entries]
    removals = sorted(old_entries - new_entries)
    for item in additions:
        lines = line_map.get(item.path) or []
        snippet = ""
        if 0 < item.line <= len(lines):
            snippet = lines[item.line - 1].strip()[:80]
        print("%s:%d:%s %s" % (item.path, item.line, item.rule, snippet))
    status = regen_result(additions, removals, allow_new)
    if status == "diff":
        print("baseline diff: +%d -%d" % (len(additions), len(removals)))
        return status
    _write_baseline_file(target, commit, new_entries)
    if status == "updated":
        print("baseline updated: +%d -%d" % (len(additions), len(removals)))
    else:
        print("baseline tightened: -%d" % len(removals))
    return status


def regen_baseline(root, target, commit, pairs, allow_new):
    old_entries = set()
    if os.path.exists(target):
        old_entries = load_baseline(target, root)
    findings, line_map, _counts = _scan_for_baseline(root, None, pairs)
    # error 级进 baseline（棘轮只减不增），FG009 的存量也一并记账：
    # 它按指纹而不是行号记账，所以挪动注释、增加行都不会让存量变成"新引入"。
    gating = [
        item for item in findings if item.severity == ERROR or item.rule == "FG009"
    ]
    return gate_and_write(target, commit, old_entries, gating, line_map, allow_new)


def build_report(root, scope, pairs, findings, gating_count, calls, baseline_hits=0):
    counts = {}
    for item in findings:
        counts[item.rule] = counts.get(item.rule, 0) + 1
    severity_counts = {ERROR: 0, WARNING: 0, INFO: 0}
    for item in findings:
        severity_counts[item.severity] = severity_counts.get(item.severity, 0) + 1

    lines = ["# false-green scan report", "root: %s" % root, "scope: %s" % scope]
    lines.append("files scanned: %d" % len(pairs))
    lines.append("CHECK_RESULT calls: %d" % calls)
    # 棘轮两栏：不在基线的本次结果，与已在基线的存量。
    lines.append("new-findings=%d baseline-hits=%d" % (len(findings), baseline_hits))
    lines.append(
        "findings: %d (error %d, warning %d, info %d); gating errors: %d"
        % (
            len(findings),
            severity_counts[ERROR],
            severity_counts[WARNING],
            severity_counts[INFO],
            gating_count,
        )
    )
    lines.append("")
    lines.append("by rule:")
    for rule in sorted(RULE_SEVERITY):
        lines.append(
            "  %s %-7s %d" % (rule, RULE_SEVERITY[rule], counts.get(rule, 0))
        )
    if findings:
        lines.append("")
        lines.append("findings:")
        for item in findings:
            lines.append("  %s" % item.format())
    return "\n".join(lines) + "\n"


SELF_TEST_CASES = {
    "fg001.sh": (
        "FG001",
        [
            'CHECK_RESULT 0 0 0 "zero equals zero"',
            'CHECK_RESULT 1 0 1 "mode 1, values differ"',
            'CHECK_RESULT x x 0 "same literal"',
        ],
    ),
    "fg002.sh": (
        "FG002",
        [
            'CHECK_RESULT 1 0 0 "mode 0, values differ"',
            'CHECK_RESULT 0 0 1 "mode 1, values equal"',
            'CHECK_RESULT 0 1 0 "mode 0, values differ"',
            'CHECK_RESULT 1 1 1 "mode 1, values equal"',
        ],
    ),
    "fg003.sh": (
        "FG003",
        [
            "echo hello",
            'CHECK_RESULT $? 0 0 "vacuous after echo"',
            ":",
            'CHECK_RESULT $? 0 0 "vacuous after colon"',
            "printf '%s\\n' x",
            'CHECK_RESULT $? 0 0 "vacuous after printf"',
            'LOG_INFO "logged"',
            'CHECK_RESULT $? 0 0 "vacuous after LOG_INFO"',
        ],
    ),
    "fg004.sh": (
        "FG004",
        [
            "true",
            "rc=$?",
            'CHECK_RESULT $? 0 0 "rc consumed by the assignment"',
        ],
    ),
    "fg005.sh": (
        "FG005",
        [
            "grep -q needle haystack",
            'CHECK_RESULT $? 0 0 "swallowed" || true',
        ],
    ),
    "fg007.sh": (
        "FG007",
        [
            '! grep -q "error marker" "${LOG}"',
            'CHECK_RESULT $? 0 0 "log must not contain the error marker"',
        ],
    ),
    "fg008.sh": (
        "FG008",
        [
            'CHECK_RESULT 127 0 "tool not visible to ${TEST_USER} (rc=127), this is not a ptrace denial"',
        ],
    ),
    # FG008 真问题：message 顶掉 mode 槽，断言无法按预期运行
    "fg008_message_in_mode.sh": (
        "FG008",
        [
            'CHECK_RESULT $? 0 "Check pwd failed."',
            'CHECK_RESULT $? 0 "Failed option: -l" 0',
            'CHECK_RESULT $? "Test passed!" "Test failed!" "yes"',
        ],
    ),
    # FG008：0 个参数，common_lib.sh 走 `Missing parameter error code` 分支
    "fg008_zero_args.sh": (
        "FG008",
        [
            "CHECK_RESULT",
        ],
    ),
    # FG013：FG008 命中（mode 位非整数）且 expect 是引号内字符串字面量。
    "fg013.sh": (
        "FG013",
        [
            'CHECK_RESULT $? "Test passed!" "Test failed!"',
        ],
    ),
    # FG013 与 FG008 同时命中的 4 参数形态：mode 槽也被人话顶掉。
    "fg013_message_in_mode.sh": (
        "FG013",
        [
            'CHECK_RESULT $? "Test passed!" "Test failed!" "yes"',
        ],
    ),
    # FG012：1 个参数，expect/mode 走缺省值 0，断言正常但失败时没有 message（warning）
    "fg012.sh": (
        "FG012",
        [
            "grep -q needle haystack",
            "CHECK_RESULT $?",
        ],
    ),
    # FG012：2 个参数，mode 走缺省值 0，断言正常但失败时没有 message（warning）
    "fg012_two_args.sh": (
        "FG012",
        [
            "grep -q needle haystack",
            "CHECK_RESULT $? 0",
        ],
    ),
    # FG012：3 个参数、mode 是整数；这条同时命中 FG001（字面量恒真），自测按两条都命中校验
    "fg012_literal.sh": (
        "FG012",
        [
            "CHECK_RESULT 0 0 0",
        ],
    ),
    # 3dd60cdcb:testcases/function-test/debug/debug/test_debug_tool_errors.sh:98 的修复前原文。
    # 固定回归样例：谁想把它降级成 FG012，必须先让这条自测变红。
    "fg008_prefix_line.sh": (
        "FG008",
        [
            '        CHECK_RESULT 127 0 "tool not visible to ${TEST_USER} (rc=127), this is not a ptrace denial: gdb=${gdb_attach_rc} strace=${strace_attach_rc}"',
        ],
    ),
    # FG010：第二次出现（回读变量）就已经会让 mugen.sh 拼出多行超时
    "fg010.sh": (
        "FG010",
        [
            "EXECUTE_T=1200",
            'LOG_INFO "the case budget is ${EXECUTE_T}s"',
        ],
    ),
    # FG010：唯一一次出现不是行首赋值（`export` 前缀同样会被 grep 到，但不是行首赋值）
    "fg010_prefix_line.sh": (
        "FG010",
        [
            "export EXECUTE_T=60",
        ],
    ),
    # FG010 正对照：注释里的第二次提及同样被 mugen.sh 的 grep 命中
    # （上游 openscap/oe_test_scanning_system.sh 的形态）
    "fg010_comment.sh": (
        "FG010",
        [
            'EXECUTE_T="60m"',
            "# the whole 60m of EXECUTE_T is spent in this scan",
        ],
    ),
    # FG011：缺工具就 exit 0，mugen 记 passed
    "fg011.sh": (
        "FG011",
        [
            "function pre_test() {",
            "    command -v ethtool >/dev/null 2>&1",
            "    if [ $? -ne 0 ]; then",
            '        LOG_WARN "ethtool is missing, skipping the case"',
            "        exit 0",
            "    fi",
            "}",
        ],
    ),
    # FG011：config_params 无条件先跑，exit 0 比 pre_test 更早把用例记 passed
    "fg011_config_params.sh": (
        "FG011",
        [
            "function config_params() {",
            "    command -v ethtool >/dev/null 2>&1",
            "    if [ $? -ne 0 ]; then",
            '        LOG_WARN "ethtool is missing, skipping the case"',
            "        exit 0",
            "    fi",
            "}",
        ],
    ),
    # FG011：run_test 的 exit 0 只能表示跳过或提前成功，两者都不该这么写
    "fg011_run_test.sh": (
        "FG011",
        [
            "function run_test() {",
            "    command -v ethtool >/dev/null 2>&1",
            "    if [ $? -ne 0 ]; then",
            '        LOG_WARN "ethtool is missing, skipping the case"',
            "        exit 0",
            "    fi",
            "}",
        ],
    ),
    # FG009：断言在 losetup -d 之前，同一函数内没有释放动作（179 ext4/xfs 的 7b）
    "fg009.sh": (
        "FG009",
        [
            "function check_release() {",
            "    grep -q loop /proc/devices",
            '    ! grep -q "${DEV}" "${TEST_DIR}/losetup.log"',
            '    CHECK_RESULT $? 0 0 "loop device ${DEV} is still attached"',
            "}",
        ],
    ),
}

SELF_TEST_CLEAN = {
    # 管道末段的 grep 才是断言语义，不能报 FG003
    "clean_pipeline.sh": [
        "printf '%s\\n' \"${v}\" | grep -q x",
        'CHECK_RESULT $? 0 0 "pipelined grep is the assertion"',
    ],
    # 显式保存返回值后再比较是正确写法，不能报 FG004
    "clean_rcvar.sh": [
        "reboot",
        "reboot_rc=$?",
        'CHECK_RESULT "${reboot_rc}" 0 0 "explicit rc capture"',
    ],
    # 期望 rc!=0 的 mode=1 写法不能报 FG001/FG002
    "clean_mode1.sh": [
        "grep -q needle haystack",
        'CHECK_RESULT $? 0 1 "expected to fail"',
    ],
    # 期望 rc=0 的正常写法
    "clean_mode0.sh": [
        "grep -q needle haystack",
        'CHECK_RESULT $? 0 0 "expected to succeed"',
    ],
    # FG013 反对照：mode 是整数（或走缺省值 0）时不报；数字/变量/命令替换也不算
    "clean_fg013.sh": [
        "grep -q needle haystack",
        'CHECK_RESULT $? 0 0 "plain numeric expect"',
        'CHECK_RESULT $? "0" 0 "quoted numeric expect"',
        'CHECK_RESULT $? "${expected_rc}" 0 "expected rc in a variable"',
        'CHECK_RESULT $? "$(printf 0)" 0 "expected rc from a command substitution"',
        'CHECK_RESULT $? "Test passed!" 0 "integer mode, expect is a string"',
        'CHECK_RESULT $? "Test passed!"',
    ],
    # 有正对照时不报 FG007
    "clean_fg007_control.sh": [
        '! grep -q "error marker" "${LOG}"',
        'CHECK_RESULT $? 0 0 "log must not contain the error marker"',
        'grep -q "ready" "${LOG}"',
        'CHECK_RESULT $? 0 0 "service must report ready"',
    ],
    # FG010：整个文件只有一次 EXECUTE_T，且是行首赋值
    "clean_fg010.sh": [
        "EXECUTE_T=600",
        'LOG_INFO "the case budget is set above; do not read the variable back"',
    ],
    # FG010 反对照：上游 mugen 的缩进 + 引号赋值，只有一个 EXECUTE_T，不能报
    "clean_fg010_mugen.sh": [
        "function pre_test() {",
        '    EXECUTE_T="600m"',
        "}",
    ],
    # FG011：pre_test 缺前置条件时 exit 255 + LOG_WARN，允许
    "clean_fg011.sh": [
        "function pre_test() {",
        "    command -v ethtool >/dev/null 2>&1",
        "    if [ $? -ne 0 ]; then",
        '        LOG_WARN "ethtool is missing"',
        "        exit 255",
        "    fi",
        "}",
    ],
    # FG011：run_test 的正常结束用 return 0，不是 exit 0
    "clean_fg011_run_test.sh": [
        "function run_test() {",
        "    command -v ethtool >/dev/null 2>&1",
        '    test "$?" -ne 0 && return 1',
        "    return 0",
        "}",
    ],
    # FG011：post_test 里的 exit 0 只提前结束清理，不改变判定，不能报
    "clean_fg011_post_test.sh": [
        "function post_test() {",
        "    rm -rf /tmp/oe_test_fg011",
        "    exit 0",
        "}",
    ],
    # FG011：文本里的 "exit 0" 一律不是违规（注释、日志文案、fixture、grep 参数）
    "clean_fg011_text.sh": [
        "function pre_test() {",
        "    # exit 0 would make mugen record this case as passed",
        '    LOG_INFO "the helper reports exit 0 when everything is fine"',
        '    grep "exit 0" "${LOG}" || true',
        "    printf '%s\\n' 'if [ -z \"${x}\" ]; then exit 0; fi' >/tmp/fg011_fixture.sh",
        "}",
    ],
    # 实参按 shell 词法切分：双引号里嵌 $(...)，其内再嵌双引号，外层实参不被截断
    "clean_quote_nested.sh": [
        'CHECK_RESULT "$(P_SSH_CMD --node 2 --cmd "firewall-cmd --state")" "running" 0 "firewalld.service not running"',
    ],
    # $() 内的 \" 转义不能提前结束外层双引号
    "clean_quote_escaped.sh": [
        r'''CHECK_RESULT "$(su postgres -c "psql -d postgres -Atqc \"SELECT count(*) FROM pg_roles WHERE rolname='${role_name}';\"" )" 1 0 "role ${role_name} should exist exactly once"''',
    ],
    # awk -F '"'：单引号里的双引号只是普通字符
    "clean_quote_awk.sh": [
        r'''CHECK_RESULT "$(grep -r -i "checksum type=" DIR-algorithm |awk -F '"' '{print $2}' |uniq)" "sha256" 0 "default algorithm fail"''',
    ],
    # 包装函数：实参全是裸位置变量，判据由调用者决定，整条跳过（不能报 FG008）
    "clean_fg008_wrapper.sh": [
        'CHECK_RESULT "$1" "$2" "$3" "$4"',
    ],
    # FG009：释放动作先执行、断言在其后，不能报
    "clean_fg009.sh": [
        "function check_release() {",
        "    grep -q loop /proc/devices",
        '    losetup -d "${DEV}"',
        '    ! grep -q "${DEV}" "${TEST_DIR}/losetup.log"',
        'CHECK_RESULT $? 0 0 "loop device ${DEV} is still attached"',
        "}",
    ],
}

# FG015：pre_test 顶层裸 exit 0 判红；run_test/if 分支/注释/here-doc 内的不算。
FG015_SELF_TEST = {
    "fg015.sh": [
        "function pre_test() {",
        '    LOG_INFO "prepare the test environment"',
        "    exit 0",
        "}",
    ],
    "fg015_run_test.sh": [
        "function run_test() {",
        "    exit 0",
        "}",
    ],
    "fg015_if.sh": [
        "function pre_test() {",
        "    if [ -x /usr/bin/ethtool ]; then",
        "        exit 0",
        "    fi",
        "}",
    ],
    "fg015_inline_if.sh": [
        "function pre_test() {",
        "    if [ -x /usr/bin/ethtool ]; then exit 0; fi",
        "}",
    ],
    "fg015_text.sh": [
        "function pre_test() {",
        "    # exit 0 would skip the environment check",
        "    cat <<'EOF' >/tmp/fg015_fixture.sh",
        "exit 0",
        "EOF",
        '    echo "exit 0"',
        "}",
    ],
}


def _write_self_test_tree(root):
    base = os.path.join(root, TARGET_DIR, "selftest")
    os.makedirs(base)
    for name, (_, body) in SELF_TEST_CASES.items():
        _write_sample(base, name, body)
    for name, body in SELF_TEST_CLEAN.items():
        _write_sample(base, name, body)
    for name, body in FG015_SELF_TEST.items():
        _write_sample(base, name, body)


def _write_sample(base, name, body):
    with open(os.path.join(base, name), "w", encoding="utf-8", newline="\n") as handle:
        handle.write("#!/bin/bash\n")
        handle.write("\n".join(body) + "\n")


def run_self_test():
    """为每条规则造最小样例，断言规则被触发，且防误报样例零违规。"""
    temp_root = tempfile.mkdtemp(prefix="false-green-selftest-")
    failures = []
    try:
        _write_self_test_tree(temp_root)
        pairs = [
            (path, read_worktree_file(temp_root, path))
            for path in list_worktree_files(temp_root)
        ]
        findings, _ = scan_files(pairs)
        by_file = {}
        for item in findings:
            by_file.setdefault(os.path.basename(item.path), []).append(item)

        for name, (rule, _) in SELF_TEST_CASES.items():
            expected = [rule]
            if name == "fg012_literal.sh":
                expected = ["FG001", "FG012"]
            elif name in (
                "fg008_message_in_mode.sh",
                "fg013.sh",
                "fg013_message_in_mode.sh",
            ):
                expected = ["FG008", "FG013"]
            found = sorted({item.rule for item in by_file.get(name, [])})
            if found == expected:
                print("%s ok (%d hit(s) in %s)" % (rule, len(by_file[name]), name))
            else:
                failures.append(
                    "%s expected rule(s) %s, got %s"
                    % (name, ", ".join(expected), found or "none")
                )

        for name, _ in SELF_TEST_CLEAN.items():
            errors = [item for item in by_file.get(name, []) if item.severity == ERROR]
            if errors:
                failures.append(
                    "%s false positive: %s" % (name, "; ".join(item.format() for item in errors))
                )
            else:
                print("false-positive %s ok (0 violation)" % name)

        expected_fg002 = len(SELF_TEST_CASES["fg002.sh"][1])
        info_fg002 = [
            item
            for item in by_file.get("fg002.sh", [])
            if item.rule == "FG002" and item.severity == INFO
        ]
        if len(info_fg002) == expected_fg002:
            print("FG002 severity ok (info, does not gate)")
        else:
            failures.append(
                "FG002 must be info-only: %d of %d findings are info"
                % (len(info_fg002), expected_fg002)
            )

        fg008 = by_file.get("fg008.sh", [])
        if len(fg008) == 1 and "not an integer" in fg008[0].message:
            print("FG008 ok (non-integer mode explained)")
        else:
            failures.append("FG008 sample: expected one hit that explains the non-integer mode")

        wrapper_hits = by_file.get("clean_fg008_wrapper.sh", [])
        if wrapper_hits:
            failures.append(
                "FG008 wrapper sample: a bare positional forwarding call must be skipped, got %s"
                % "; ".join(item.format() for item in wrapper_hits)
            )
        else:
            print("FG008 ok (positional forwarding wrapper skipped)")

        mode_hits = [
            item for item in by_file.get("fg008_message_in_mode.sh", [])
            if item.rule == "FG008"
        ]
        if len(mode_hits) == 3 and all(item.rule == "FG008" for item in mode_hits):
            print("FG008 caught the three real message-in-mode lines")
        else:
            failures.append(
                "FG008 real samples: expected 3 FG008 hits for the message-in-mode forms, got %s"
                % ("; ".join(item.format() for item in mode_hits) or "none")
            )

        fg013_samples = ("fg013.sh", "fg013_message_in_mode.sh")
        for name in fg013_samples:
            hits = [item for item in by_file.get(name, []) if item.rule == "FG013"]
            if (
                len(hits) == 1
                and hits[0].severity == WARNING
                and "quoted string literal" in hits[0].message
            ):
                print("FG013 ok (string expect is warning-only in %s)" % name)
            else:
                failures.append(
                    "FG013 sample %s: expected one warning about the string expect, got %s"
                    % (name, "; ".join(item.format() for item in hits) or "none")
                )
        clean_fg013 = [
            item for item in by_file.get("clean_fg013.sh", []) if item.rule == "FG013"
        ]
        if not clean_fg013:
            print("FG013 ok (numeric/variable/command-substitution expects skipped)")
        else:
            failures.append(
                "FG013 clean sample false positive: %s"
                % "; ".join(item.format() for item in clean_fg013)
            )

        fg015_positive = [
            item for item in by_file.get("fg015.sh", []) if item.rule == "FG015"
        ]
        if (
            len(fg015_positive) == 1
            and fg015_positive[0].line == 4
            and fg015_positive[0].severity == ERROR
            and fg015_positive[0].message == FG015_MESSAGE
        ):
            print("FG015 ok (bare exit 0 in pre_test() flagged)")
        else:
            failures.append(
                "FG015 positive sample: expected one error at line 4, got %s"
                % ("; ".join(item.format() for item in fg015_positive) or "none")
            )
        for name, label in (
            ("fg015_run_test.sh", "exit 0 in run_test()"),
            ("fg015_if.sh", "exit 0 in an if branch"),
            ("fg015_inline_if.sh", "exit 0 in an inline if branch"),
            ("fg015_text.sh", "exit 0 in comments, strings and here-doc"),
        ):
            hits = [item for item in by_file.get(name, []) if item.rule == "FG015"]
            if hits:
                failures.append(
                    "FG015 negative sample (%s) false positive: %s"
                    % (label, "; ".join(item.format() for item in hits))
                )
            else:
                print("FG015 ok (no hit for %s)" % label)

        fg008_zero = by_file.get("fg008_zero_args.sh", [])
        if len(fg008_zero) == 1 and "no arguments" in fg008_zero[0].message:
            print("FG008 ok (zero-argument call explained)")
        else:
            failures.append(
                "FG008 zero-args sample: expected one hit for the empty argument list, got %s"
                % "; ".join(item.format() for item in fg008_zero)
            )

        fg012_names = ("fg012.sh", "fg012_two_args.sh", "fg012_literal.sh")
        for name in fg012_names:
            hits = [item for item in by_file.get(name, []) if item.rule == "FG012"]
            if (
                len(hits) == 1
                and hits[0].severity == WARNING
                and "failure message is missing" in hits[0].message
            ):
                print("FG012 ok (missing message is warning-only in %s)" % name)
            else:
                failures.append(
                    "FG012 sample %s: expected one warning about the missing message, got %s"
                    % (name, "; ".join(item.format() for item in hits) or "none")
                )

        fg010 = by_file.get("fg010.sh", [])
        if len(fg010) == 1 and "occurs 2 times" in fg010[0].message:
            print("FG010 ok (second occurrence explained)")
        else:
            failures.append(
                "FG010 sample: expected one hit that names the repeated occurrence, got %s"
                % "; ".join(item.format() for item in fg010)
            )
        fg010_prefix = by_file.get("fg010_prefix_line.sh", [])
        if len(fg010_prefix) == 1 and "not an `EXECUTE_T=` assignment" in fg010_prefix[0].message:
            print("FG010 ok (leading-assignment rule explained)")
        else:
            failures.append(
                "FG010 prefix sample: expected one hit explaining the missing leading assignment, got %s"
                % "; ".join(item.format() for item in fg010_prefix)
            )
        fg010_comment = by_file.get("fg010_comment.sh", [])
        if (
            len(fg010_comment) == 1
            and fg010_comment[0].line == 3
            and "occurs 2 times" in fg010_comment[0].message
        ):
            print("FG010 ok (comment mention is in scope)")
        else:
            failures.append(
                "FG010 comment sample: expected the comment-only second mention at line 3, got %s"
                % "; ".join(item.format() for item in fg010_comment)
            )
        fg011_samples = {
            "fg011.sh": "pre_test",
            "fg011_config_params.sh": "config_params",
            "fg011_run_test.sh": "run_test",
        }
        for name, function in fg011_samples.items():
            hits = by_file.get(name, [])
            if (
                len(hits) == 1
                and hits[0].line == 6
                and ("in %s()" % function) in hits[0].message
            ):
                print("FG011 ok (exit 0 inside %s() flagged)" % function)
            else:
                failures.append(
                    "FG011 sample %s: expected one hit at line 6 naming %s(), got %s"
                    % (name, function, "; ".join(item.format() for item in hits))
                )

        # 真实回归样例：命中的行号必须是 2（第 1 行是 shebang），且只有一条 FG008
        prefix_hits = [
            item
            for item in by_file.get("fg008_prefix_line.sh", [])
            if item.rule == "FG008" and item.line == 2
        ]
        all_prefix_hits = by_file.get("fg008_prefix_line.sh", [])
        if len(prefix_hits) == 1 and len(all_prefix_hits) == 1:
            print("FG008 caught the pre-fix line")
        else:
            failures.append(
                "FG008 must catch the pre-fix line at line 2 (got %d hit(s): %s)"
                % (len(all_prefix_hits), "; ".join(item.format() for item in all_prefix_hits))
            )
        fg008_samples = [
            name for name, (rule, _) in SELF_TEST_CASES.items() if rule == "FG008"
        ]
        fg012_samples = [
            name for name, (rule, _) in SELF_TEST_CASES.items() if rule == "FG012"
        ]
        fg013_samples = [
            name for name, (rule, _) in SELF_TEST_CASES.items() if rule == "FG013"
        ]
        print(
            "sample counts: FG008=%d (%s), FG012=%d (%s)"
            % (
                len(fg008_samples),
                ", ".join(sorted(fg008_samples)),
                len(fg012_samples),
                ", ".join(sorted(fg012_samples)),
            )
        )
        print(
            "sample counts: FG013=%d (%s)"
            % (len(fg013_samples), ", ".join(sorted(fg013_samples)))
        )
        print(
            "sample counts: FG015=%d (%s)"
            % (len(FG015_SELF_TEST), ", ".join(sorted(FG015_SELF_TEST)))
        )

        # FG014 的自测放在最后写：它要另造 fixtures，早写会污染上面按文件名的断言
        _self_test_fg014(temp_root, failures)
        _self_test_fg000(failures)
        _self_test_baseline(failures)
        _self_test_stale_deletion(failures)
    finally:
        shutil.rmtree(temp_root, ignore_errors=True)

    if failures:
        for failure in failures:
            print("FAIL %s" % failure)
        print("self-test failed")
        return 1
    print("self-test passed")
    return 0


# FG014 自测用的站点级豁免：只豁免这一行原文，用来证明"豁免按内容、不按行号"。
FG014_SELFTEST_EXEMPTIONS = (
    (
        "testcases/selftest/fg014_exempt.sh",
        'CHECK_RESULT 0 0 0 "level 9 output is larger than level 1"',
        "self-test: 与 xz 豁免同形态（恒通过，但被站点豁免）",
    ),
)


def _self_test_fg014(temp_root, failures):
    """FG014：恒通过形态判红；`$?`/`1 0 0`/`124 0 0` 判绿；豁免按内容不按行号。"""
    base = os.path.join(temp_root, TARGET_DIR, "selftest")
    exempt_name = "fg014_exempt.sh"
    other_name = "fg014_other.sh"
    dollar_name = "fg014_dollar.sh"
    expect_fail_name = "fg014_expect_fail.sh"
    libs_base = os.path.join(temp_root, "libs")
    os.makedirs(libs_base, exist_ok=True)

    _write_sample(
        base,
        other_name,
        [
            "function run_test() {",
            '    CHECK_RESULT 0 0 0 "same shape, other file, no exemption"',
            "}",
        ],
    )
    _write_sample(
        base,
        exempt_name,
        [
            "# 豁免锚是行原文：这一行是注释，改了行号也不影响",
            "function run_test() {",
            '    CHECK_RESULT 0 0 0 "level 9 output is larger than level 1"',
            "}",
        ],
    )
    _write_sample(
        base,
        dollar_name,
        [
            "function run_test() {",
            '    CHECK_RESULT $? 0 1 "legit"',
            '    CHECK_RESULT "$rc" 0 1 "legit too"',
            "}",
        ],
    )
    # po 指定的两类"期望失败"形态：写死但是恒红，属设计意图，必须绿
    _write_sample(
        base,
        expect_fail_name,
        [
            "function run_test() {",
            '    CHECK_RESULT 1 0 0 "expected failure branch"',
            '    CHECK_RESULT 124 0 0 "timeout branch"',
            '    CHECK_RESULT 0 0 1 "mode=1 means equal fails"',
            "}",
        ],
    )
    _write_sample(
        libs_base,
        "fg014_lib.sh",
        [
            "function helper() {",
            "    CHECK_RESULT 0 0 0",
            "}",
        ],
    )

    def scan():
        pairs = [
            (path, read_worktree_file(temp_root, path))
            for path in list_worktree_files(temp_root, FG014_TARGET_DIRS)
        ]
        return fg014_findings(pairs, FG014_SELFTEST_EXEMPTIONS)

    def hits_for(name):
        return [item for item in scan() if os.path.basename(item.path) == name]

    # 1) 正例：其它文件里的恒通过形态必须红（证明豁免是站点级，不是模式级）
    other_hits = hits_for(other_name)
    if len(other_hits) == 1 and other_hits[0].severity == ERROR:
        print(
            "FG014 ok (always-pass shape flagged)"
        )
    else:
        failures.append(
            "FG014 positive sample: expected one error in %s, got %s"
            % (other_name, "; ".join(item.format() for item in other_hits) or "none")
        )

    # 2) 例外：被豁免的原文（此处行号是 4，说明豁免与行号无关）
    exempt_hits = hits_for(exempt_name)
    if not exempt_hits:
        print("FG014 ok (exempted line is green, anchored on the source text, not the line number)")
    else:
        failures.append(
            "FG014 exemption sample: expected no hit in %s, got %s"
            % (exempt_name, "; ".join(item.format() for item in exempt_hits))
        )

    # 3) 反例：`$?` / `"$rc"` 不是字面量，不扫
    dollar_hits = hits_for(dollar_name)
    if not dollar_hits:
        print("FG014 ok (`CHECK_RESULT $? 0 1` and `\"$rc\" 0 1` are not scanned)")
    else:
        failures.append(
            "FG014 negative sample: runtime values must not be scanned, got %s"
            % "; ".join(item.format() for item in dollar_hits)
        )

    # 4) po 指定的两类"故意恒红"必须绿：`1 0 0`、`124 0 0`（外加 `0 0 1`）
    expect_fail_hits = hits_for(expect_fail_name)
    if not expect_fail_hits:
        print("FG014 ok (`1 0 0`, `124 0 0`, `0 0 1` are green: intentional always-fail)")
    else:
        failures.append(
            "FG014 intentional-always-fail sample: expected no hit in %s, got %s"
            % (expect_fail_name, "; ".join(item.format() for item in expect_fail_hits))
        )

    # 5) 行号漂移：在豁免行前面再插一行注释，行号变了仍必须绿
    _write_sample(
        base,
        exempt_name,
        [
            "# 再插一行：行号从 4 变成 5",
            "# 豁免锚是行原文：改了行号也不影响",
            "function run_test() {",
            '    CHECK_RESULT 0 0 0 "level 9 output is larger than level 1"',
            "}",
        ],
    )
    shifted = hits_for(exempt_name)
    if not shifted:
        print("FG014 ok (inserting a comment line above the exemption keeps it green)")
    else:
        failures.append(
            "FG014 line-shift sample: expected no hit after the line number changed, got %s"
            % "; ".join(item.format() for item in shifted)
        )

    # 6) 文案改动 ⇒ 重新判红（预期行为：改文案必须同步改豁免）
    _write_sample(
        base,
        exempt_name,
        [
            "# 再插一行：行号从 4 变成 5",
            "# 豁免锚是行原文：改了行号也不影响",
            "function run_test() {",
            '    CHECK_RESULT 0 0 0 "level 6 output is larger than level 1"',
            "}",
        ],
    )
    changed = hits_for(exempt_name)
    if len(changed) == 1:
        print("FG014 ok (changing the exemption text turns it red again, as documented)")
    else:
        failures.append(
            "FG014 changed-text sample: expected the edited line to be flagged again, got %s"
            % ("; ".join(item.format() for item in changed) or "none")
        )

    # 7) mode 省略（`CHECK_RESULT 0 0`）同样属于恒通过，必须红
    _write_sample(
        base,
        "fg014_no_mode.sh",
        [
            "function run_test() {",
            "    CHECK_RESULT 0 0",
            "}",
        ],
    )
    no_mode = hits_for("fg014_no_mode.sh")
    if len(no_mode) == 1:
        print("FG014 ok (`CHECK_RESULT 0 0` with the omitted mode is red too)")
    else:
        failures.append(
            "FG014 omitted-mode sample: expected one hit, got %s"
            % ("; ".join(item.format() for item in no_mode) or "none")
        )

    # 8) libs/ 也在扫描范围
    lib_hits = [
        item for item in scan() if item.path.startswith("libs/")
    ]
    if len(lib_hits) == 1 and lib_hits[0].line == 3:
        print("FG014 ok (%s:%d flagged, libs/ is in scope)" % (lib_hits[0].path, lib_hits[0].line))
    else:
        failures.append(
            "FG014 libs sample: expected one hit under libs/, got %s"
            % ("; ".join(item.format() for item in lib_hits) or "none")
        )

    # 9) 真实豁免必须活的、且真的绿：读仓库里的 xz 用例
    repo_root = _find_repo_root(os.path.dirname(os.path.abspath(__file__)))
    by_path = {}
    missing = []
    for path, text, _reason in FG014_EXEMPTIONS:
        full = os.path.join(repo_root, path)
        if not os.path.isfile(full):
            # openruyi/os 这类分支没有 mugen 用例树：脚本三支共用，缺文件时只跳过
            # 真实树校验，不能因此判 self-test 失败。文件存在时死条目检查照旧。
            missing.append(path)
            continue
        content = read_worktree_file(repo_root, path)
        by_path[path] = content
        source_lines = [one.strip() for one in content.splitlines()]
        if text not in source_lines:
            failures.append(
                "FG014 dead exemption (the source line is gone or was reworded): %s: %s"
                % (path, text)
            )
    real_hits = fg014_findings(list(by_path.items()), FG014_EXEMPTIONS)
    exempt_texts = set(text for _p, text, _r in FG014_EXEMPTIONS)
    leaked = [
        item
        for item in real_hits
        if item.fingerprint.split(":", 2)[2].strip() in exempt_texts
    ]
    if leaked:
        failures.append(
            "FG014 real exemptions must be green, got %s"
            % "; ".join(item.format() for item in leaked)
        )
    elif missing:
        print(
            "FG014 ok (exemption files absent in this tree, real-tree check skipped: %s)"
            % ", ".join(sorted(set(missing)))
        )
    else:
        print(
            "FG014 ok (the two xz exemption lines are green on the real tree; "
            "%d always-pass site(s) in the same file are judged by the rule)" % len(real_hits)
        )


def _self_test_fg000(failures):
    """FG000：空树默认 rc=1 并报 FG000；显式 --allow-empty 时 rc=0。"""
    empty_root = tempfile.mkdtemp(prefix="false-green-empty-")
    try:
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured), contextlib.redirect_stderr(captured):
            rc = main(["--root", empty_root])
        output = captured.getvalue()
        if rc == 1 and "FG000" in output and "no files scanned" in output:
            print("FG000 ok (empty tree fails with rc=1)")
        else:
            failures.append(
                "FG000 empty tree: expected rc=1 with a FG000 message, got rc=%d output=%r"
                % (rc, output.strip())
            )

        captured = io.StringIO()
        with contextlib.redirect_stdout(captured), contextlib.redirect_stderr(captured):
            rc = main(["--root", empty_root, "--allow-empty"])
        output = captured.getvalue()
        if rc == 0 and "FG000 ok (empty scan allowed)" in output:
            print("FG000 ok (empty tree passes with --allow-empty)")
        else:
            failures.append(
                "FG000 --allow-empty: expected rc=0 with the FG000 ok line, got rc=%d output=%r"
                % (rc, output.strip())
            )
    finally:
        shutil.rmtree(empty_root, ignore_errors=True)


def _self_test_baseline(failures):
    """片段锚 / k 序号 / 分组校验 / regen 闸，全部在临时树上跑，不依赖真仓库。"""
    temp_root = tempfile.mkdtemp(prefix="false-green-baseline-")
    try:
        # a: 片段锚 round-trip：生成 -> 读回 -> 命中同一条
        rel = "testcases/selftest/anchor.sh"
        lines = ["#!/bin/bash", "", "echo   hi   >  out", "tail"]
        item = Finding(rel, 3, "FG003", "created a file")
        apply_anchor_keys([item], {rel: lines})
        expected = "%s:FG003:%s:#1" % (rel, fragment_sha12(lines[2]))
        base = os.path.join(temp_root, "roundtrip.txt")
        _write_baseline_file(base, "1" * 40, {expected})
        if item.key == expected and expected in load_baseline(base, temp_root):
            print("baseline ok (snippet anchor round-trip)")
        else:
            failures.append(
                "baseline round-trip: expected %r, got %r" % (expected, item.key)
            )

        # b: 同文件同片段两处，k=1/2 各自命中不同行
        rel_k = "testcases/selftest/k.sh"
        lines_k = ["echo 1 > f", " echo  1  >  f ", "x"]
        first = Finding(rel_k, 1, "FG003", "m")
        second = Finding(rel_k, 2, "FG003", "m")
        apply_anchor_keys([first, second], {rel_k: lines_k})
        if (
            first.anchor.endswith(":#1")
            and second.anchor.endswith(":#2")
            and first.anchor.rsplit(":#", 1)[0] == second.anchor.rsplit(":#", 1)[0]
        ):
            print("baseline ok (k index separates duplicate snippets)")
        else:
            failures.append(
                "baseline k index: %r / %r" % (first.anchor, second.anchor)
            )

        # c1: 当前多一处（k_max=1、n=2）→ REANCHOR-NEEDS-REVIEW
        group = (rel_k, "FG003", fragment_sha12(lines_k[0]))
        writes, review, stale = plan_migration(
            {group: [(1, lines_k[0])]}, {group: 2}
        )
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured):
            print_migration_review(review)
        text = captured.getvalue()
        if (
            review
            and not writes
            and not stale
            and "REANCHOR-NEEDS-REVIEW" in text
            and "k_max=1 current=2" in text
        ):
            print(
                "baseline ok (REANCHOR-NEEDS-REVIEW when current has one extra occurrence)"
            )
        else:
            failures.append(
                "baseline extra-occurrence check: writes=%r review=%r stale=%r output=%r"
                % (writes, review, stale, text)
            )

        # c2: 当前少一处（k_max=2、n=1）→ REANCHOR-NEEDS-REVIEW
        writes, review, stale = plan_migration(
            {group: [(1, lines_k[0]), (7, lines_k[0])]}, {group: 1}
        )
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured):
            print_migration_review(review)
        text = captured.getvalue()
        if (
            review
            and not writes
            and not stale
            and "k_max=2 current=1" in text
        ):
            print(
                "baseline ok (REANCHOR-NEEDS-REVIEW when current is missing one occurrence)"
            )
        else:
            failures.append(
                "baseline missing-occurrence check: writes=%r review=%r stale=%r output=%r"
                % (writes, review, stale, text)
            )

        # c3: 片段全变（k_max=1、n=0）→ STALE，逐条打印旧行原文后丢弃
        writes, review, stale = plan_migration({group: [(1, "echo old > f")]}, {})
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured):
            print_migration_stale(stale)
        text = captured.getvalue()
        if (
            stale
            and not writes
            and not review
            and "STALE " in text
            and "old-line=echo old > f" in text
            and text.count("STALE ") == 1
        ):
            print("baseline ok (STALE drops anchors whose snippet is gone)")
        else:
            failures.append(
                "baseline stale check: writes=%r review=%r stale=%r output=%r"
                % (writes, review, stale, text)
            )

        # d: regen 闸：新增 >0 且无 --allow-new → 只报 diff、不写盘
        gate = os.path.join(temp_root, "gate.txt")
        old_item = Finding("testcases/selftest/old.sh", 1, "FG003", "m")
        old_item.anchor = "testcases/selftest/old.sh:FG003:%s:#1" % ("a" * 12)
        _write_baseline_file(gate, "2" * 40, {old_item.key})
        with open(gate, "r", encoding="utf-8") as handle:
            before = handle.read()
        new_item = Finding(rel, 3, "FG003", "created a file")
        new_item.anchor = expected
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured):
            status = gate_and_write(
                gate, "3" * 40, {old_item.key}, [new_item], {rel: lines}, False
            )
        with open(gate, "r", encoding="utf-8") as handle:
            after = handle.read()
        text = captured.getvalue()
        if status == "diff" and "baseline diff: +1 -1" in text and before == after:
            print("baseline ok (regen gate refuses new entries without --allow-new)")
        else:
            failures.append(
                "baseline regen gate: status=%r output=%r written=%s"
                % (status, text, before != after)
            )

        # e: 只有消失 → rc 等价 0、写盘、打 tightened
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured):
            status = gate_and_write(gate, "4" * 40, {old_item.key}, [], {}, False)
        with open(gate, "r", encoding="utf-8") as handle:
            after = handle.read()
        text = captured.getvalue()
        if (
            status == "tightened"
            and "baseline tightened: -1" in text
            and old_item.key not in after
        ):
            print("baseline ok (regen tightened write when only entries disappear)")
        else:
            failures.append(
                "baseline tighten: status=%r output=%r" % (status, text)
            )
    finally:
        shutil.rmtree(temp_root, ignore_errors=True)


def _git_fixture(base_files, head_files):
    """造一个两 commit 的临时仓库，返回 (root, base_commit)。"""
    root = tempfile.mkdtemp(prefix="false-green-migrate-")

    def run(args):
        result = subprocess.run(
            ["git", "-C", root] + args,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        if result.returncode != 0:
            raise RuntimeError(result.stderr.decode("utf-8", "replace"))
        return result.stdout.decode("utf-8", "replace")

    def write_all(files):
        for rel_path, lines in files.items():
            full = os.path.join(root, rel_path)
            parent = os.path.dirname(full)
            if parent:
                os.makedirs(parent, exist_ok=True)
            with open(full, "w", encoding="utf-8", newline="\n") as handle:
                handle.write("\n".join(lines) + "\n")

    run(["init", "-q"])
    run(["config", "user.email", "selftest@example.invalid"])
    run(["config", "user.name", "selftest"])
    write_all(base_files)
    run(["add", "-A"])
    run(["commit", "-q", "-m", "base"])
    base = run(["rev-parse", "HEAD"]).strip()
    for rel_path, lines in head_files.items():
        full = os.path.join(root, rel_path)
        if lines is None:
            os.remove(full)
            continue
        with open(full, "w", encoding="utf-8", newline="\n") as handle:
            handle.write("\n".join(lines) + "\n")
    run(["add", "-A"])
    run(["commit", "-q", "-m", "head"])
    return root, base


def _migration_case_fixture(base_lines, head_lines, anchor_line, rule):
    rel = "testcases/selftest/mig.sh"
    extra = "testcases/selftest/keep.sh"
    base_files = {
        rel: base_lines,
        extra: ["#!/bin/bash"],
        "libs/locallibs/common_lib.sh": ["# fixture"],
    }
    head_files = {rel: head_lines}
    root, base = _git_fixture(base_files, head_files)
    target = os.path.join(root, ".github", "false_green_baseline.txt")
    os.makedirs(os.path.dirname(target), exist_ok=True)
    content = (
        "# generated by: selftest\n# commit: %s\n# format: test fixture\n"
        "# (fixture)\n%s:%d:%s\n" % (base, rel, anchor_line, rule)
    )
    with open(target, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(content)
    return root, base, rel, target, content


def _run_migration_case(base_lines, head_lines, anchor_line, rule):
    root, base, rel, target, content = _migration_case_fixture(
        base_lines, head_lines, anchor_line, rule
    )
    captured = io.StringIO()
    with contextlib.redirect_stdout(captured):
        rc = migrate_baseline(root, target)
    with open(target, "r", encoding="utf-8") as handle:
        after = handle.read()
    forms, minus, plus, worst_removed, worst_added = stale_deletion_forms(
        root, base, rel, {}
    )
    return {
        "root": root,
        "rc": rc,
        "output": captured.getvalue(),
        "unchanged": after == content,
        "written": after != content,
        "forms": forms,
        "minus": minus,
        "plus": plus,
        "worst": (worst_removed, worst_added),
    }


def _self_test_stale_deletion(failures):
    """S1/S2/S3 与反例（替换断言）的假迁移，全部在临时 git 仓库里跑。"""
    base_assert = [
        "#!/bin/bash",
        "echo a",
        "echo b",
        'CHECK_RESULT $? 0 0 "x"',
        "echo c",
    ]
    cases = []

    # a 文件被删：-U0 下整文件删除（S1，同时 -行 > +行 也会命中 S2）
    case = _run_migration_case(base_assert, None, 4, "FG003")
    cases.append(("a", case))
    # b 净删除 1 行（-2 +1）：S2
    case = _run_migration_case(
        base_assert, ["#!/bin/bash", "echo a", "echo d", "echo c"], 4, "FG003"
    )
    cases.append(("b", case))
    # c 同一个 hunk 里删掉断言、只加一行无关代码：S3
    case = _run_migration_case(
        base_assert,
        ["#!/bin/bash", "echo a", "echo b", "echo unrelated", "echo c"],
        4,
        "FG003",
    )
    cases.append(("c", case))
    # d 反例：CHECK_RESULT 0 0 0 -> LOG_INFO（今晚 17 条的真实形态）必须是 STALE
    case = _run_migration_case(
        ["#!/bin/bash", "echo a", 'CHECK_RESULT 0 0 0 "m"', "echo c"],
        ["#!/bin/bash", "echo a", 'LOG_INFO "m"', "echo c"],
        3,
        "FG001",
    )
    cases.append(("d", case))
    # e 注释里的 CHECK_RESULT 不计入 removed_assert（否则 2>1 会误判 S3）
    case = _run_migration_case(
        [
            "#!/bin/bash",
            "echo a",
            'CHECK_RESULT 0 0 0 "m"',
            "# CHECK_RESULT 0 0 0 已删除",
            "echo c",
        ],
        [
            "#!/bin/bash",
            "echo a",
            'LOG_INFO "m"',
            "echo unrelated",
            "echo c",
        ],
        3,
        "FG001",
    )
    cases.append(("e", case))

    results = {}
    for name, case in cases:
        results[name] = case
    try:
        a = results["a"]
        if (
            a["rc"] == 1
            and "STALE-DELETION-SUSPECT" in a["output"]
            and "forms=S1" in a["output"]
            and a["unchanged"]
        ):
            print(
                "migrate ok (S1 deleted file is suspect, rc=1, baseline untouched, "
                "hunk -%d/+%d)" % (a["worst"][0], a["worst"][1])
            )
        else:
            failures.append("migrate S1 case failed: rc=%d output=%r" % (a["rc"], a["output"]))

        b = results["b"]
        if (
            b["rc"] == 1
            and "STALE-DELETION-SUSPECT" in b["output"]
            and "S2" in b["forms"]
            and b["unchanged"]
        ):
            print(
                "migrate ok (S2 net deletion -%d/+%d is suspect, rc=1, baseline untouched)"
                % (b["minus"], b["plus"])
            )
        else:
            failures.append("migrate S2 case failed: rc=%d output=%r" % (b["rc"], b["output"]))

        c = results["c"]
        if (
            c["rc"] == 1
            and "STALE-DELETION-SUSPECT" in c["output"]
            and c["forms"] == ["S3"]
            and c["worst"] == (1, 0)
            and c["unchanged"]
        ):
            print(
                "migrate ok (S3 assertion removed in a -U0 hunk, worst-hunk -assert/+repl=-%d/+%d, "
                "rc=1, baseline untouched)" % c["worst"]
            )
        else:
            failures.append("migrate S3 case failed: forms=%r worst=%r output=%r" % (c["forms"], c["worst"], c["output"]))

        d = results["d"]
        if (
            d["rc"] == 0
            and "STALE " in d["output"]
            and "SUSPECT" not in d["output"]
            and d["written"]
        ):
            print(
                "migrate ok (CHECK_RESULT->LOG_INFO replacement stays STALE, rc=0, file rewritten)"
            )
        else:
            failures.append("migrate counterexample failed: rc=%d output=%r" % (d["rc"], d["output"]))

        e = results["e"]
        if (
            e["rc"] == 0
            and "STALE " in e["output"]
            and "SUSPECT" not in e["output"]
            and e["worst"] == (1, 1)
            and e["minus"] == 2
            and e["plus"] == 2
        ):
            print(
                "migrate ok (comment `# CHECK_RESULT ...` is not counted: "
                "worst-hunk -assert/+repl=-%d/+%d, path-diff -%d/+%d)"
                % (e["worst"][0], e["worst"][1], e["minus"], e["plus"])
            )
        else:
            failures.append("migrate comment case failed: rc=%d worst=%r output=%r" % (e["rc"], e["worst"], e["output"]))
    finally:
        for _name, case in cases:
            shutil.rmtree(case["root"], ignore_errors=True)


def build_parser():
    parser = argparse.ArgumentParser(
        description="scan mugen scripts for false-green CHECK_RESULT patterns"
    )
    parser.add_argument("--root", help="repository root (defaults to the script's repository)")
    parser.add_argument("--rev", help="scan the tree of a git revision instead of the worktree")
    parser.add_argument("--self-test", action="store_true", help="run built-in rule self tests")
    parser.add_argument(
        "--allow-empty",
        action="store_true",
        help="treat a scan of zero files as OK (prints `FG000 ok (empty scan allowed)`)",
    )
    parser.add_argument(
        "--regen-baseline",
        metavar="FILE",
        help="write a path:RULE:sha1_12:#k baseline (new findings need --allow-new)",
    )
    parser.add_argument(
        "--allow-new",
        action="store_true",
        help="with --regen-baseline: allow writing newly introduced baseline entries",
    )
    parser.add_argument(
        "--migrate-baseline",
        metavar="FILE",
        help="rewrite a legacy path:line:RULE baseline as path:RULE:sha1_12:#k snippet anchors",
    )
    parser.add_argument("--baseline", metavar="FILE", help="baseline file; hits are skipped")
    parser.add_argument(
        "--diff-base",
        metavar="REF",
        help="judge error-level violations only on lines added in REF...HEAD (plus worktree changes)",
    )
    parser.add_argument("--report", metavar="FILE", help="write the full report to FILE")
    return parser


def _emit_annotations(findings):
    if os.environ.get("GITHUB_ACTIONS", "").lower() != "true":
        return
    for item in findings:
        level = "error" if item.severity == ERROR else "warning"
        message = item.message.replace("%", "%25").replace("\r", "").replace("\n", " ")
        print(
            "::%s file=%s,line=%d,title=%s::%s"
            % (level, item.path, item.line, item.rule, message)
        )


def main(argv=None):
    args = build_parser().parse_args(argv)

    if args.self_test:
        return run_self_test()

    root = os.path.abspath(
        args.root or _find_repo_root(os.path.dirname(os.path.abspath(__file__)))
    )
    if args.rev and args.diff_base:
        sys.stderr.write("ERROR --rev and --diff-base cannot be combined\n")
        return 2

    if args.migrate_baseline:
        return migrate_baseline(root, args.migrate_baseline)

    if args.rev:
        pairs = read_rev_tree(root, args.rev)
        scope = "rev %s" % args.rev
    else:
        paths = list_worktree_files(root)
        pairs = [(path, read_worktree_file(root, path)) for path in paths]
        scope = "full scan"

    # FG000：空扫描必须在跑任何规则之前失败。没有文件时所有规则都"通过"，
    # 这恰恰是最危险的假绿（--root 指错、Windows 上误传 MSYS 路径都会走到这里）。
    if not pairs:
        if not args.allow_empty:
            sys.stdout.write(
                "ERROR FG000 no files scanned under %s (check --root path; "
                "on Windows pass E:\\..., not /tmp/...)\n" % root
            )
            return 1
        print("FG000 ok (empty scan allowed)")

    if args.regen_baseline:
        if args.rev:
            commit = run_git(root, ["rev-parse", args.rev]).strip()
        else:
            commit = run_git(root, ["rev-parse", "HEAD"]).strip()
        return regen_baseline(root, args.regen_baseline, commit, pairs, args.allow_new)

    if args.diff_base:
        scope = "diff-base %s (error verdict limited to added lines)" % args.diff_base

    findings, calls = scan_files(pairs)

    # FG014 的扫描范围比其它规则宽（还要看 libs/）：它自己取树，单独归并，
    # 不改变 FG001~FG013 只扫 testcases 的既有口径。
    if args.rev:
        fg014_pairs = read_rev_tree(root, args.rev, FG014_TARGET_DIRS)
    else:
        fg014_pairs = [
            (path, read_worktree_file(root, path))
            for path in list_worktree_files(root, FG014_TARGET_DIRS)
        ]
    findings.extend(fg014_findings(fg014_pairs))
    findings.sort(key=lambda item: (item.path, item.line, item.rule))
    # 片段锚要在 diff-base 过滤之前算，k 序号才与整棵树一致。
    apply_anchor_keys(findings, build_line_map(pairs + fg014_pairs))

    if args.diff_base:
        added = collect_diff_added(root, args.diff_base)
        findings = [
            item
            for item in findings
            if item.severity != ERROR or (item.path, item.line) in added
        ]

    baseline_path = args.baseline
    if baseline_path is None:
        default_baseline = os.path.join(root, DEFAULT_BASELINE)
        if os.path.exists(default_baseline):
            baseline_path = default_baseline
    baseline_hits = 0
    if baseline_path:
        if not os.path.exists(baseline_path):
            sys.stderr.write("ERROR baseline %s does not exist\n" % baseline_path)
            return 2
        baseline = load_baseline(baseline_path, root)
        baseline_hits = len([item for item in findings if item.key in baseline])
        findings = [item for item in findings if item.key not in baseline]
        scope = "%s; baseline %s" % (scope, _display_path(baseline_path, root))

    gating = [item for item in findings if item.severity == ERROR]
    report = build_report(root, scope, pairs, findings, len(gating), calls, baseline_hits)
    sys.stdout.write(report)
    if args.report:
        with open(args.report, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(report)
    _emit_annotations(findings)
    return 1 if gating else 0


if __name__ == "__main__":
    sys.exit(main())
