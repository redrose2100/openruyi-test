# diag-20261222

本套件由用例集 157（openruyi-test-diag-20261222b）执行，平台解析 commitId = 01d5b46e1e8b31631bd9d41806ae92d8315e1ba8。
本分支头在其后只追加过文档（本 README）。可执行核对：

    git diff --stat 01d5b46e1..HEAD -- testcases/ suite2cases/ ':!testcases/diag-test/diag-20261222/README.md'
    # 期望：空输出。README 自身在 testcases/ 下，所以必须排除它；其余任何一行输出都说明用例代码变了。

不要用不带排除的 `git diff … -- testcases/ suite2cases/` 判空——README 本身会命中，那条命令只能证明"除了 README 没别的变化"，不能独立证明代码未变。

本套件是只读诊断探针：把几组"机上事实"一次性取回日志，供人判断，不做产品断言。
它只存在于 `verify/` 分支，永不合并进 mugen/os/openruyi 主链。

## 三个用例与各自判据

| 用例 | 做什么 | 判据 |
|------|--------|------|
| `diag_01_probe_pkg_names` | 12 个包名探针：`rpm -q` / `dnf list --available` / `rpm -q --whatprovides` 各取一个字段 | `probe_done==12`，只守跑完；**不判**任何包名是否存在 |
| `diag_02_probe_firewalld_reset` | 毒化（`--permanent --set-target=DROP`、`--add-icmp-block-inversion`、`--runtime-to-permanent`、`--reload`）→ 断言毒化生效 → `firewalld_reset` → 断言恢复 | 见用例内 10 个 `FWDIAG step=<n>`；恢复三条：inversion=no、permanent target=default、default-zone=public |
| `diag_03_probe_postgresql_dir` | 只读探针：`/run/postgresql` 目录、`rpm -ql` 文件、tmpfiles scriptlet（L1/L2/L3 三级取数）、`systemd-tmpfiles --cat-config`、`/var/lib/pgsql` 权限、geneve modinfo | 行数交给分析端（见下）；用例自身只断言 `probe_done==7` |

## 复核命令

```bash
# 1) diag_03 行数判据（分析端执行）
grep -c 'PGPROBE ' <log>            # 必须 ≥ 7
grep -o 'PGPROBE \(installed\|dirs\|files\|proc\|cat\|stat\|geneve\|path\)' <log> | sort -u | wc -l   # 必须 = 8
# 不足 ⇒ 结论只能写"探针未跑完（N/7）"，禁止写任何"目录不存在/包没装"的结论

# 2) diag_03 来源标注（分析端执行）
grep 'PGPROBE path' <log>           # 先贴这行原文
grep 'PGPROBE proc' <log>           # 再贴这行
# L2=已装、从 rpm 数据库读 scriptlet；L3=未装、从下载的 rpm 读；
# L3-unavailable=取不到，proc 内容是 dnf 报错原文（不是 scriptlet），报告里必须点明
```

`PGPROBE` 的七个计数行是 `dirs / files / proc / cat / stat / geneve / path`；
`installed` 行是 L1 的安装态证据，不计入 `probe_done`，但属于复核 grep 的八个标签之一。
`dnf download` 不可用时还会多一行 `PGPROBE download <原文>`，同样不计入计数。

## 本套件不做什么

不装包、不 `systemctl`、不 `initdb`/`pg_ctl`；唯一写操作是 `/tmp/pgprobe`（`post_test` 第一行 `rm -rf`）。
`diag_03` 的全部断言只有"六/七行都打出来了"，内容一律是证据，不是断言。
