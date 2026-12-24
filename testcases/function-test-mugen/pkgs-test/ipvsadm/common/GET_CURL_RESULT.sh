#!/usr/bin/bash
count=0
# 每次 curl 的 stderr 与退出码都要留证：VIP 不通时 curl 不产生 stdout，
# 只看 result_curl.txt 只能得到"行数变少"，分不清是后端不响应还是 VIP 不可达。
: >/tmp/result_curl.stderr
while [ "$count" -lt 6 ]
do
    count=$((count+1))
    # -m 10：VIP 被防火墙丢包时连接会挂在 TCP 超时上，6 次串行会把用例拖到分钟级，
    # 也让"防火墙是否生效"这种带等待的判断无法收敛。
    curl -sS -m 10 ipvs_vip >>/tmp/result_curl.txt 2>>/tmp/result_curl.stderr
    printf 'curl attempt %s rc=%s\n' "${count}" "$?" >>/tmp/result_curl.stderr
done
