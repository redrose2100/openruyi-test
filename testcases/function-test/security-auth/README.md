# security-auth 用例集

## 能力边界

- `test_security_auth_pam_auth` 的 PAM 口令修改面用 `su - <user> -c passwd` 把 `passwd` 放进目标账号的上下文执行，原因是上游 pam_pwquality 默认不约束 root：
  [boundary] root password change bypasses pwquality (enforce_for_root=off, upstream default)
  若被测系统打开 `enforce_for_root`，该面照常成立，只是不再依赖这条边界。
- `test_security_auth_pam_limits` 的 `%wheel` 前置：仅当 `/etc/sudoers` 或 `/etc/sudoers.d` 中不存在 `%wheel ALL=(ALL...) ALL` 时才创建 `/etc/sudoers.d/99-pam-wheel-test`，`visudo -c` 必须通过，`post_test` 删除并把 `sudoers.d` 清单与 `/etc/sudoers` 非空行数同 `pre_test` 快照比对。
