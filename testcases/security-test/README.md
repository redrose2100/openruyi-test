# security-test（os 分支）

安全用例的共享说明。设计文档见 `doc/os/安全测试设计.md`；用例遵循"一例一检查点、
前置缺失判红、断言生效值"的约定。

## 1 套件与用例数

| 套件 | 用例数 | 说明 |
| --- | --- | --- |
| `kernel-hardening` | 14 | 内核 sysctl 加固项 13 例 + `/proc/kallsyms` 非特权可见性 1 例 |
| `file-permission` | 12 | 关键文件权限 10 例 + 全局 world-writable 扫描 1 例 + SUID 基线 1 例 |
| `binary-hardening` | 8 | 抽样 ELF 加固属性 6 例 + SUID ELF 1 例 + 可执行栈 1 例（文件 capabilities 基线 BH-09 的脚本与采集能力已入库，但套件注册与基线走批次 2） |
| `auth-remote` | 14 | `sshd -T` 生效配置 |
| `cve-kernel-2011-2017` / `cve-kernel-2018-2021` / `cve-kernel-2022-2026` | 见各 `ltp_map.json` | LTP 映射的 CVE 回归 |
| `audit-integrity` | 1 | audit 规则真的在产生审计记录（不是"配置文件里有规则"） |

## 2 断言口径

- 每个用例至少一条能失败的 `CHECK_RESULT`：期望值未达即判红，不存在"打印告警后
  放行"的分支（`LOG_WARN` + `return 0` / `exit 0` 会把断言降级成恒真）。
- 前置缺失（缺包、缺工具、不能 stat、对象不存在）判红，不判跳过。`exit 255`
  只留给"本环境根本不可能构造"的场景（需要第二台机器、公网源等）。
- 基线类用例（`binary-hardening/baseline/`、`file-permission/baseline/`）在基线
  文件缺失、条目数与 `entries=` 不一致时判红，不使用魔法阈值或占位值。
- 数据一律来自本发行版自带内容（本机文件、本机 `rpm` 数据库、本机服务状态），
  不访问外站。

## 3 已知差距（业界默认不达标）

测量日期：**2026-12-21**。测量对象：外层 openEuler 24.03 SP2 x86_64，内层
openRuyi 26.11 riscv64。下面五项在两家发行版的默认安装上都不达标。

| 检查点 | 期望 | openEuler 24.03 SP2 | openRuyi 26.11 | 用例 |
| --- | --- | --- | --- | --- |
| `kernel.kptr_restrict` | ≥ 1 | 0 | 0 | TC-SEC-KH-01 |
| `kernel.kexec_load_disabled` | = 1 | 0 | 0 | TC-SEC-KH-06 |
| `vm.mmap_min_addr` | ≥ 65536 | 4096 | 4096 | TC-SEC-KH-08 |
| `fs.suid_dumpable` | = 0 | 2 | 2 | TC-SEC-KH-11 |
| 普通用户读 `/proc/kallsyms` 的非零地址行数 | = 0 | 131137 | 128522 | TC-SEC-KH-14 |

- 这五项**保持判红**（源码里标注 `[INDUSTRY-GAP]`），与 `auth-remote` 的
  `[INDUSTRY-GAP]` 用例同一口径：红是回归驱动，不是脚本缺陷。
- 早期版本把这五项写成"断言失败后 `LOG_WARN` + `return 0`"以便不阻塞套件，那等于
  `CHECK_RESULT` 只在达标时被调用——断言恒真，检查点不存在，默认值恶化也发现不了。
  现在改为直接判红，见各用例 `run_test` 里的 `[INDUSTRY-GAP]` 注释。
- 其余内核加固项（`dmesg_restrict`、`randomize_va_space`、`yama.ptrace_scope`、
  `unprivileged_bpf_disabled`、`perf_event_paranoid`、`protected_hardlinks`、
  `protected_symlinks`、`tcp_syncookies`、`rp_filter`）一直是硬断言。

## 4 实机基线

| 基线文件 | 采集对象 | 采集日期 | 使用者 |
| --- | --- | --- | --- |
| `binary-hardening/baseline/coverage.txt` | openRuyi 26.11 riscv64 | 2026-12-21 | TC-SEC-BH-01…06 |
| `binary-hardening/baseline/caps-openruyi-26.11.txt` | openRuyi 26.11 riscv64 | 待采（平台任务 `--collect`） | TC-SEC-BH-09（批次 2） |
| `file-permission/baseline/suid-openruyi-26.11.txt` | 历史参考，已删除 | 2026-12-21 | TC-SEC-FP-12 判定已改为 rpm 记录位比对 |
| `file-permission/baseline/suid-openEuler-24.03.txt` | 历史参考，已删除 | 2026-12-21 | TC-SEC-FP-12 判定已改为 rpm 记录位比对 |

`binary-hardening` 基线的文件名随 `/etc/os-release` 的 `ID-VERSION_ID` 变化，用例不做跨镜像回落：
镜像上没有本镜像的基线就判红，避免拿另一份数值衡量当前镜像。`file-permission` 的 SUID 判定
已不读发行版基线文件，改为磁盘 SUID 位与 rpm 数据库记录位的双向比对。
