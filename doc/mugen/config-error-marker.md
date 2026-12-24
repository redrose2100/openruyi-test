# 套件配置错误标记 `.config_error`

平台（百草）把一套用例跑成什么样，判据只有退出码和结果目录。`mugen.sh` 遇到**我们自己
把套件配错**时打一条 `LOG_ERROR` 后 `exit 2`，平台侧看不出这是配置问题，会当成被测
系统的缺陷。为此框架在原有日志之外多写一个标记文件。

## 位置与格式

`/opt/os-autotest/results/<suite>/.config_error`（与 `.retried` 同目录；`mugen.sh` 里
写作 `${OET_PATH}/results/<suite>/.config_error`，生产环境 `OET_PATH` 就是
`/opt/os-autotest`）。

固定四行，键名与顺序不变：

```
suite_config_error=<kind>
suite_config_error_detail=<单行，不含换行>
runner_cmd_rc=<mugen.sh 退出码>
at=<date -Is 的值>
```

`detail` 里出现换行/回车时压平成空格——读方按行取键值，多一行就把四行契约撑破。

## 四种 kind

| kind | 触发条件 | 框架里的落点 |
| --- | --- | --- |
| `duplicate_suite` | `suite2cases` 下同名 `<suite>.json` 出现在多个目录（`find_suite_json` 返回 2） | `run_test_suite` / `-f` / `-r` |
| `suite_not_found` | 找不到 `<suite>.json`；json 里的 `path` 解析失败或目录不存在；json 读不出 `cases` | `run_test_suite` / `require_suite_dir` / `-f` / `-r` |
| `case_not_in_suite` | 请求的用例名不在套件 json 的 `cases` 里（只有 `-r` 能走到） | `run_test_case` |
| `zero_cases_executed` | 套件 json 的 `cases` 为空，即声明 0 例 | `run_test_suite` |

`-a` 与 `-f/-r` 两种模式都写：`-a` 里坏套件记一条并跳过、跑完好套件后统一 `exit 2`；
`-f/-r` 立即 `exit 2`。`case_not_in_suite` 是唯一不 `exit 2` 的分支（保持原有
`return 1`，`-r` 最终按统计行退出），它的 `runner_cmd_rc` 记 1。

`suite2cases` 下一个 json 都没有时没有套件名、无处落盘，只保留原来的 `LOG_ERROR`。

## 谁写谁读

- 写方：本仓 `mugen.sh`。写失败只 `LOG_WARN`，不改任何退出码语义。
- 读方：`mugen-generator` 仓的 `os-autotest-runner/lib/os_autotest.py`，不在本仓。
  它在每套开始前删旧的 `.config_error`，套结束时读第 1 行定 `config_error`，用例状态
  枚举仍是 `blocked`。

契约两侧共用，路径、键名、四个 kind 的取值都不要单方面改；改了另一边就对不上。
