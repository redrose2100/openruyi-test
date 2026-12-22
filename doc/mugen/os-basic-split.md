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
