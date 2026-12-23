# os-basic 拆分为 3 套

## 拆前基线

- 基线 commit（拆前 mugen 头）：`6b9e98136`
- 原套件：`suite2cases/function-test-mugen/basic-test/os-basic.json`，322 例
- 202 轮实测 total 721.4 min

202 轮 total 721.4 min 已超过 obsp `task_timeout` 43200s（12h）上限，单套在超时时间内跑不完，只会被整体超时终止。因此按原 `cases` 顺序连续切为三块，不重排、不排序，用例条目与套级参数逐字保留。

## 三套映射

| 套名 | idx 区间 | 例数 | 首个用例 | 末个用例 |
| --- | --- | --- | --- | --- |
| os-basic | 0..106 | 107 | oe_test_enable_hugepage | oe_test_disk_tuned_new |
| os-basic-2 | 107..213 | 107 | oe_test_disk_tuned_install | oe_test_bzless |
| os-basic-3 | 214..321 | 108 | oe_test_true | oe_test_realpath |

三套 `path` 同为 `$OET_PATH/testcases/function-test-mugen/basic-test/os-basic`；套级 `machine num` / `machine type` / `add network interface` / `add disk` 三套相同，且与原 json 逐字一致（`2` / `"kvm"` / `2` / `[2, 2, 2, 2]`）。

## 套名取自 json 文件名

平台侧套名 = `suite2cases` 下 json 文件名去掉 `.json`，`path` 只用于定位脚本目录。依据 oepkgs/oepkgs-baicao dev `53797b43`：`OtpSuiteCollectionServiceImpl:807` `.suiteName(fileName.replace(".json", ""))`；`OtpSuiteCollectionServiceImpl:566` `jsonFiles.put(fileName, suiteDetail)`（去重键同为文件名）。

所以三套共用同一 `path` 不会合并；反之同名 json 放在不同目录会互相覆盖，新建套件时不可重名。

## 历史对比的聚合口径

历史报告（185 / 202 / 218）与拆分后的对比一律按**用例名**聚合，不按套名：拆分只移动了分套边界，用例名和脚本没变，按名聚合才是跨拆分前后可比的口径。

报告里凡引用 `os-basic` 的耗时或结果，需注明"已拆为 os-basic / os-basic-2 / os-basic-3"，避免把其中一套当作原 322 例全集。

## 二次拆分：3 套 → 4 套（仍是清单级）

- 基线 `4ad0d1234`，322 例，按单例实测耗时重新分箱为 79 / 81 / 81 / 81，每套约 152.9 min。
- **清单级切分，物理目录仍只有一个**：`testcases/function-test-mugen/basic-test/os-basic`。四份 json（`os-basic.json` / `os-basic-2.json` / `os-basic-3.json` / `os-basic-4.json`）的 `path` 全部指向它，套级字段四套一致（`machine num` 2 / `machine type` kvm / `add network interface` 2 / `add disk` [2,2,2,2]），用例条目逐字保留，只改各套的 `cases` 清单。
- 四份清单两两无交集，并集等于拆分前的 322 例。
- 套名依旧取自 json 文件名，四套共用同一 `path` 不会合并（依据见上节）。

### 若将来要做物理切分

必须同时处理 18 个脚本的相对 source：17 例 `source ../common/net_lib.sh`（`oe_test_net_*` / `oe_test_nmcli_*`）与 1 例 `source ../common/disk_lib.sh`（`oe_test_disk_schedule_specific`），四箱分布为 4 / 4 / 6 / 4。把用例目录移到 `os-basic-2/3/4/` 后 `../common` 不再存在，这些用例会直接 source 失败：要么在三个新目录各复制一份 `common/{net_lib.sh,disk_lib.sh}`（新增 .sh 文件），要么改这些 source 行（等于改用例内容，破坏零改动约束）。

另注意目录与用例不是 1:1：24 个目录不止一个用例，其中 16 个目录内的用例分属不同的套（如 `oe_test_lslogins` 6 例跨 4 套、`oe_test_server_fontconfig` 5 例跨 3 套），另有 6 个用例是 suite 根下的裸 `.sh`。物理切分只能逐个 `.sh` 移动，不能整目录移动。
