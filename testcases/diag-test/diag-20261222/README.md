# diag-20261222

本套件由用例集 157（openruyi-test-diag-20261222b）执行，该集解析到的 commitId = 01d5b46e1e8b31631bd9d41806ae92d8315e1ba8。
**该集之后本分支的用例代码有改动**（探针列修正与新增读数，见下节），下一次任务必须重新解析本分支头，
不能沿用 157 的 commitId。核对当前分支相对 157 改了什么：

    git diff --stat 01d5b46e1..HEAD -- testcases/ suite2cases/
    # 期望：恰好列出 diag_01/diag_02/diag_03 与本 README；出现别的路径即为越界改动。

不要用不带排除的 `git status` 判"代码未变"：README 自身在 testcases/ 下，会一直命中。

本套件是只读诊断探针：把几组"机上事实"一次性取回日志，供人判断，不做产品断言。
它只存在于 `verify/` 分支，永不合并进 mugen/os/openruyi 主链。

## 三个用例与各自判据

| 用例 | 做什么 | 判据 |
|------|--------|------|
| `diag_01_probe_pkg_names` | 8 个改名候选 × 三列仓库侧事实：`dnf -q repoquery <name>`（rc + 命中行数 + 首个命中）、`rpm -q <name>`（仅表已装）、`dnf -q repoquery --whatprovides <实际命令路径>`（包名清单）+ `command -v` | `probe_done==8`，只守跑完；**不判**任何包名是否存在 |
| `diag_02_probe_firewalld_reset` | 毒化（`--set-target=DROP` 写 **runtime**、`--add-icmp-block-inversion`、`--runtime-to-permanent`、`--reload`）→ 断言毒化生效 → `firewalld_reset` → 断言恢复 | 见用例内 10 个 `FWDIAG step=<n>`；毒化两条：inversion=yes、permanent target=DROP；恢复三条：inversion=no、permanent target=default、default-zone=public |
| `diag_03_probe_postgresql_dir` | 只读探针：`/run/postgresql` 目录、`rpm -ql` 文件、tmpfiles scriptlet（L1/L2/L3 三级取数 + L3 全量 `scripts_head40`/`rpmfiles`/`rpminfo`）、`systemd-tmpfiles --cat-config`、`/var/lib/pgsql` 权限、geneve modinfo、`/tmp/.s.PGSQL.*`、`ss -lnp` 5432、`/run` 属主 | 行数交给分析端（见下）；用例自身只断言 `probe_done==10` |

## 复核命令

```bash
# 1) diag_03 行数判据（分析端执行）
grep -c 'PGPROBE ' <log>            # 必须 ≥ 10
grep -o 'PGPROBE \(installed\|dirs\|files\|proc\|cat\|stat\|geneve\|sock\|listen\|run\|path\)' <log> | sort -u | wc -l   # 必须 = 11
# 不足 ⇒ 结论只能写"探针未跑完（N/10）"，禁止写任何"目录不存在/包没装"的结论

# 2) diag_03 来源标注（分析端执行）
grep 'PGPROBE path' <log>           # 先贴这行原文
grep 'PGPROBE proc' <log>           # 再贴这行
# L2=已装、从 rpm 数据库读 scriptlet；L3=未装、从下载的 rpm 读；
# L3-unavailable=取不到，proc 内容是 dnf 报错原文（不是 scriptlet），报告里必须点明
```

`PGPROBE` 的十个计数行是 `dirs / files / proc / cat / stat / geneve / sock / listen / run / path`；
`installed` 行是 L1 的安装态证据，不计入 `probe_done`，但属于复核 grep 的十一个标签之一。
L3 另有 `scripts_head40`（多行，`rpm -qp --scripts` 前 40 行原文）、`rpmfiles`（rpm 内 tmpfiles/pgsql 路径）、
`rpminfo`（`rpm -qp --info` 前 12 行）三行，同样不计入计数。
`dnf download` 不可用时还会多一行 `PGPROBE download <原文>`，同样不计入计数。

## 本套件不做什么

不装包、不 `systemctl`、不 `initdb`/`pg_ctl`；唯一写操作是 `/tmp/pgprobe`（`post_test` 第一行 `rm -rf`）。
`diag_03` 的全部断言只有"十行都打出来了"，内容一律是证据，不是断言。
