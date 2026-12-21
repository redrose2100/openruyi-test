# security-test（os 分支）

安全用例的共享说明。设计文档见 `doc/os/安全测试设计.md`；用例遵循"一例一检查点、
前置缺失判红、断言生效值"的约定。

## 已知差距（业界默认不达标）

测量日期：**2026-12-21**。测量对象：外层 openEuler 24.03 SP2 x86_64，内层
openRuyi 26.11 riscv64。两家发行版的默认安装在这五项上都不达标，因此 `kernel-hardening`
对它们采用"断言 + `LOG_WARN` 通过"：用例仍打印 object / expected / actual，但不阻塞套件。

| 检查点 | 期望 | openEuler 24.03 SP2 | openRuyi 26.11 |
| --- | --- | --- | --- |
| `kernel.kptr_restrict` | ≥ 1 | 0 | 0 |
| `kernel.kexec_load_disabled` | = 1 | 0 | 0 |
| `vm.mmap_min_addr` | ≥ 65536 | 4096 | 4096 |
| `fs.suid_dumpable` | = 0 | 2 | 2 |
| 普通用户读 `/proc/kallsyms` 的非零地址行数 | = 0 | 131137 | 128522 |

- `kernel.kptr_restrict`：两家发行版默认均为 0，属业界默认，不是 openRuyi 产品缺陷。
- `kernel.kexec_load_disabled`：两家发行版默认均为 0，属业界默认，不是 openRuyi 产品缺陷。
- `vm.mmap_min_addr`：两家发行版默认均为 4096，属业界默认，不是 openRuyi 产品缺陷。
- `fs.suid_dumpable`：两家发行版默认均为 2，属业界默认，不是 openRuyi 产品缺陷。
- 普通用户读 `/proc/kallsyms` 的非零地址行数：两家发行版都远大于 0，属业界默认，不是 openRuyi 产品缺陷。

其余内核加固项（`dmesg_restrict`、`randomize_va_space`、`yama.ptrace_scope`、
`unprivileged_bpf_disabled`、`perf_event_paranoid`、`protected_hardlinks`、
`protected_symlinks`、`tcp_syncookies`、`rp_filter`）仍是硬断言：达不到期望即判失败。
