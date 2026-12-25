# 包级测试覆盖报告（实测统计，不是设计文档）

由 `gen/gen_pkg_cases.py` 从 `filelists.xml.gz` 生成，`--check` 逐字节比对。

- repo: `https://boat.openruyi.cn/creek/rva23/repodata/repomd.xml`
- repo-revision: `1797901984`
- filelists sha256: `1eff7da0791d44b7057bc1382904c274a21ab9d2b9a3ef186e7efa25a6e4a357`
- 包数: 1000；套数: 1042；用例数: 7323；单套上限: 40 例

## 每包例数分布

| 每包例数 | 包数 | 占比 |
| --- | --- | --- |
| 1-2 | 48 | 4.8% |
| 3-5 | 691 | 69.1% |
| 6-10 | 146 | 14.6% |
| 11-20 | 67 | 6.7% |
| 21-40 | 31 | 3.1% |
| >40（溢出到 -2、-3……） | 17 | 1.7% |

最大单包例数: 305；最小单包例数: 2

## 每类用例条数

| 类 | 条数 |
| --- | --- |
| install（安装/卸载） | 1000 |
| meta（元数据自洽） | 1000 |
| bin（可执行） | 3728 |
| unit（systemd unit） | 546 |
| conf（配置文件） | 292 |
| lib（共享库） | 535 |
| mod（语言模块） | 222 |
| 合计 | 7323 |

## 溢出套清单（包名 → 套数）

| 包名 | 例数 | 套数 |
| --- | --- | --- |
| systemd | 305 | 8 |
| coreutils | 105 | 3 |
| util-linux | 132 | 4 |
| nss | 77 | 2 |
| openldap | 151 | 4 |
| sssd | 41 | 2 |
| texlive | 230 | 6 |
| lvm2 | 60 | 2 |
| glusterfs | 178 | 5 |
| mariadb | 49 | 2 |
| zfs | 87 | 3 |
| libvirt-daemon-driver-others | 54 | 2 |
| ceph-test | 153 | 4 |
| lxc | 42 | 2 |
| git-core | 198 | 5 |
| sg3_utils | 87 | 3 |
| postfix | 60 | 2 |
