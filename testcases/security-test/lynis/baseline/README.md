# lynis 基线

`test_security_lynis_01_hardening_index.sh` 只断言 **Hardening index 总分不低于基线**，
不逐条断言 lynis 的单项检查：index 与条目名跨版本会漂，逐项断言必然变成永久红。

## 1 采集口径

```
image    : openRuyi 26.11 riscv64 (PRETTY_NAME="openRuyi 26.11", kernel 7.3.6-1.0_575.1.or)
lynis     : 3.1.6 (openRuyi Base 仓库的 lynis-3.1.6-4.17.or)
command  : lynis audit system --quick --no-colors
date     : 2026-12-22
host     : qemu-system-riscv64 模拟的 riscv64 客户机
duration : 约 790 秒（模拟环境下单次评估耗时，真实硬件更快）
runs     : 1（单次采集值，非多次取最小）
```

采集机上只额外装了 `lynis` 本身，未装 openscap / clevis 等测试套件里的其它包。

## 2 文件格式

```
# hardening_index=63 image="openRuyi 26.11 riscv64" ...   <- 采数元信息，'#' 开头
hardening_index=63                                        <- 唯一被读取的阈值
```

用例只从**非注释行**取 `hardening_index=NN`：

* 基线文件不存在 → 判红，日志给出期望路径与实际「文件不存在」。
* 文件存在但没有非注释的 `hardening_index=NN` → 判红，日志给出缺的键和文件实际内容。
* 取值上不使用魔法阈值，也不在用例里做 `-5` 之类的容差：index 掉了就是掉了。

## 3 更新方式

换镜像版本或升级 lynis 后重新采集一次，按同样格式改写本文件即可；改动必须同时
在提交说明里写清镜像版本、lynis 版本与采集日期。
