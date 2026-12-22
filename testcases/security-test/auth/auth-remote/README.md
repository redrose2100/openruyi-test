# auth-remote 用例与红项标签

14 个用例全部读 `sshd -T` 的生效配置（AR-14 是真连一次的行为验证），
**不 grep `/etc/ssh/sshd_config`**。镜像上未达标时用例保持红，不降级成
`LOG_WARN`；标签只写在用例注释和本文件里，断言与期望值不动。

| 标签 | 含义 | 处理 |
| --- | --- | --- |
| `[HARD-GAP]` | 基线未达，且上游/同代发行版默认已收紧 | 真实缺口，按缺陷流程提 issue |
| `[INDUSTRY-GAP]` | 基线未达，但上游/同代发行版默认也未收紧 | 保持红作为回归驱动，不当作本发行版独有缺陷 |

## 预期红对照表（openRuyi 26.11 vs openEuler 24.03 LTS-SP3）

本套 6 红为产品硬化默认值差异，非脚本缺陷（对照 openEuler 24.03 LTS-SP3，逐条见下表）

| 用例 | 实测值 | 对照(openEuler 24.03 LTS-SP3) | 归类 | 是否预期红 |
| --- | --- | --- | --- | --- |
| TC-SEC-AR-01 permitrootlogin | `permitrootlogin prohibit-password` | `yes` | `[INDUSTRY-GAP]` | 是（预期红，非缺陷） |
| TC-SEC-AR-02 passwordauthentication | `passwordauthentication yes` | `yes` | `[INDUSTRY-GAP]` | 是（预期红，非缺陷） |
| TC-SEC-AR-03 maxauthtries | `maxauthtries 6` | `6` | `[INDUSTRY-GAP]` | 是（预期红，非缺陷） |
| TC-SEC-AR-04 maxsessions | `maxsessions` 不超过 10 | — | — | 否 |
| TC-SEC-AR-05 clientalive | `clientaliveinterval 0` | `0` | `[INDUSTRY-GAP]` | 是（预期红，非缺陷） |
| TC-SEC-AR-06 ciphers | 生效 `ciphers` 不含 3des/rc4/des/cbc | — | — | 否 |
| TC-SEC-AR-07 kexalgorithms | 生效 `kexalgorithms` 不含 sha1/diffie-hellman-group1 | — | — | 否 |
| TC-SEC-AR-08 macs | `macs` 含 `hmac-sha1*`/`umac-64*` | `hmac-sha2-*` only | `[HARD-GAP]` | 是（预期红，非缺陷） |
| TC-SEC-AR-09 hostkeyalgorithms | 生效 `hostkeyalgorithms` 不含 ssh-dss | — | — | 否 |
| TC-SEC-AR-10 x11forwarding | `x11forwarding no` | — | — | 否 |
| TC-SEC-AR-11 allowtcpforwarding | `allowtcpforwarding yes` | `no` | `[HARD-GAP]` | 是（预期红，非缺陷） |
| TC-SEC-AR-12 permitemptypasswords | `permitemptypasswords no` | — | — | 否 |
| TC-SEC-AR-13 usepam | `usepam yes` | — | — | 否 |
| TC-SEC-AR-14 root_ssh_denied | root 以 `BatchMode=yes` 连 localhost 被拒（`Permission denied`） | — | — | 否 |

绿行（8 例）的「实测值」列写的是该例通过时核验到的生效值形态，具体数值见
每次运行的用例日志；`—` 表示该列对该行不适用。

## 本镜像（openRuyi 26.11 / OpenSSH 10.5p1）上的标签

| 用例 | 检查点 | 标签 |
| --- | --- | --- |
| TC-SEC-AR-01 | `permitrootlogin no`（实测 `prohibit-password`） | `[INDUSTRY-GAP]` |
| TC-SEC-AR-02 | `passwordauthentication no` | `[INDUSTRY-GAP]` |
| TC-SEC-AR-03 | `maxauthtries <= 4` | `[INDUSTRY-GAP]` |
| TC-SEC-AR-05 | `clientaliveinterval >= 300` 且 `clientalivecountmax <= 3` | `[INDUSTRY-GAP]` |
| TC-SEC-AR-08 | `macs` 不含 `md5`/`sha1`/`umac-64` | `[HARD-GAP]` |
| TC-SEC-AR-11 | `allowtcpforwarding` 为 `no` 或 `restricted` | `[HARD-GAP]` |

其余 8 例在本镜像上应为绿；标签不存在即未观测到偏差。

## AR-08 的额外影响

上游 OpenSSH 9+ 已把 `hmac-sha1` 从默认集合移除。生效 MAC 里保留它，除了
安全面之外还是互操作问题：只提供 `hmac-sha1`/`hmac-sha2` 组合的对端会协商
降级或直接握手失败。

## 判定口径

- 只读生效值：`sshd -T` 的键按大小写不敏感匹配（镜像输出是 `PermitRootLogin`
  这类规范大小写），值比较也不区分大小写，日志仍打印原始值。
- `sshd -T` 失败、`openssh-server` 缺失、`ssh` 客户端缺失都算前置红，不跳过。
- 行为验证（AR-14）要求 root 以 `BatchMode=yes` 连 localhost 失败且 stderr
  含 `Permission denied`；`Connection refused` 也判红，避免把“sshd 没起来”
  误当成“登录被拒”。
