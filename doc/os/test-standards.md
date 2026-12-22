# os 分支测试标准

所有进 `testcases/` 的用例必须满足本文件。缺一条即为缺陷，CI 门禁或评审必须拦下。

## 1 断言标准

1. **断言必须能失败**：禁止下列形态
   - `LOG_WARN "..."; return 0`（警告后当通过）
   - `CHECK_RESULT 0 0 0`（恒通过）
   - "对象不存在即通过"（`grep -v`、`grep -c` = 0、`! grep`）而**没有正对照**
2. **判定语句前取证据**：判定用的值必须在判定之前拿到，且实测值与期望值都进日志。
3. **不在恒定成立的分支里写断言**：例如 `if [ -f X ]; then test -f X; fi`。
4. **一条用例一个检查点**：失败时看用例名就知道哪个对象坏了。

## 2 环境与产品必须分开

```
exit 255（跳过）只给"本环境不可能构造"：
   无空闲盘 / 无第二块盘 / 缺设备 / 缺模块 / 平台不提供的能力
一律判红（不得 255）：
   包没装好 / 文件缺失 / 配置缺项 / 服务起不来
```

跳过的用例必须打**独立一行**：`skip_reason=<固定枚举值>`，便于统计与 grep。

## 3 依赖与外部内容

- 禁止在测试运行时依赖外站：外部发行版镜像、tarball、他人 repo、需要联网的测试框架。
- 允许依赖的只有**本发行版仓库内的包**（`DNF_INSTALL`）；缺包即判红，不许"探测不到就跳过"。
- 上游套件（LTP / blktests / xfstests / kselftest）必须以 RPM 形式进入本项目仓库后使用。

## 4 隔离与恢复

- 用例不得依赖其它用例留下的状态；每条自带 `pre_test` / `run_test` / `post_test`。
- 改动系统状态的（时钟、firewalld、sysctl、repo 文件、unit enable 状态、mount、loop 设备）
  必须 `pre_test` 记录原值、`post_test` 无条件还原。
- 临时对象（挂载点、loop、临时用户、临时容器）必须在 `post_test` 拆干净。

## 5 预算与时长

- 每个 `.sh` 必须显式声明 `EXECUTE_T`（要覆盖 `pre_test` 的装包时间）。
- **单套 total < 12 小时（平台硬上限），建议 < 6 小时**。
- 套大小 **20–30 例**；下限 20（准备成本摊不动），上限由"执行段 ≤ 3 小时"决定。
- 例外：执行段远大于准备段的重活套件（如全仓检查 4 例 × 5–40 分钟）不受 20 例下限约束。

## 6 多机

- 需要在 `suite2cases` 里显式写 `machine num`；多机场景独立成 `*-multi` 套件。
- 运行时若分配机器数少于声明，用例应 skip 并打印 `allocated=M expected=N`，不得拼空变量执行。

## 7 命名

```
目录        小写 + 连字符（pkg-mgmt、svc-resource、log-audit）
用例        test_<类简称>_<NN>_<行为>.sh      NN 两位、类内连续
包级        testcases/function-test/packages/<包名>/test_pkgcheck_{install,entries,conf}.sh
上游        test_<工具>_<组>.sh（如 test_ltp_cgroup.sh）
suite json  文件名在 suite2cases/ 树内唯一（平台以 fileName 为套件身份，同名不同目录会互相覆盖）
包级套件    一律 pkg-<包名>.json（避免与 behavior/matrix 的套名冲突）
smoke 一词  只允许出现在 smoke-test/ 与其套件名里
```

## 8 禁止项

- `trap … EXIT`（会覆盖框架的救援路径，`post_test` 不再执行）
- 修改 `libs/locallibs/**`（框架三支必须逐字节相同，改动会触发同步门禁）
- 在 `testcases/` 下放需要平台执行的裸 JSON 素材（平台只扫 `suite2cases/`；用例自带素材放用例目录内）

## 9 失败归因（六分类）

```
[S] 脚本问题（判据错、取值错、假断言）
[P] 产品缺陷（内核/发行版/打包）
[E] 环境（无盘、无设备、机器不可达、镜像缺能力）
[T] 超时（含 [T-suite-cap] 套级 12h 截断、[T-suite-incomplete] 结果数不足）
[F] 偶发（需两次以上证据）
[?] 证据不足（不得默认记为通过）
```

## 10 报告口径

- 通过率用主口径 `passed/(passed+failed)`，skip 单列，blocked 单列且不进分母。
- 每份终表必须写：跑的 `commitId`、该轮是否有套件未全量执行（套名 / 声明 N / 实际 M）。
- "红转 skip"与"红转绿"分两栏；转 skip 的必须带 `skip_reason` 原文，且不计入通过率改善。
- 引用上游套件结果时用 `total`（含准备段），不引 `exec`（会让人误以为包级测试很快）。

## 11 长输出与上游套件

任何输出量大（>1000 行）或用例内嵌第三方测试框架（LTP / blktests / xfstests / kselftest / fio）的用例，
**必须在用例输出的最后**打印结构化结果，任何人 `tail` 日志即可看到结论：

```
UPSTREAM_RESULT tool=<工具> group=<组> total=N pass=N fail=N skip=N brok=N new_fail=N verdict=<PASS|FAIL|SKIP|UNKNOWN> duration=<秒>
===== UPSTREAM RESULT =====   （人读块，紧随其后）
...
```

约束：字段固定、顺序固定、值内不许空格；解析失败必须 `verdict=UNKNOWN`（不得判 PASS）；
跳过路径也必须打印（`verdict=SKIP` + `skip_reason`）；摘要是用例输出的最后一段。
完整格式与实现约束见 `upstream-plan.md` §3。
