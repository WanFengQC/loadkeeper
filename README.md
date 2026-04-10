# load20

这是一个纯容器内的高负载方案，目标是把宿主机的 `load average` 长时间推到 `20` 以上。

设计原则：

- 不挂载宿主机目录
- 不使用 `privileged`
- 不修改宿主机内核参数
- 不创建宿主机系统服务
- 删除容器后，持续负载立即消失

当前版本不是固定 worker 数，而是自适应模式：

- 启动时识别容器可见 CPU 数和架构
- 周期性读取 `/proc/loadavg`
- 以 `TARGET_LOAD` 为目标动态调整 `stress-ng --cpu` 的 worker 数
- 默认控制区间是：低于 `15` 加压，高于 `30` 减压，目标值为 `20`

默认环境变量：

- `TARGET_LOAD=20`
- `LOWER_LOAD_BOUND=15`
- `UPPER_LOAD_BOUND=30`
- `CHECK_INTERVAL=15`
- `MIN_CPU_WORKERS=24`
- `MAX_CPU_WORKERS=256`
- `WORKER_STEP_MULTIPLIER=4`
- `VM_WORKERS=0`
- `HDD_WORKERS=0`
- `MATRIX_WORKERS=0`

为什么这样更适合你的三台机器：

- 对 `1C1G` 机器，固定开很多 CPU worker 通常已经能把 load 推很高
- 对 `4C24G` 机器，固定 64 个 worker 不一定始终最合适，自适应补压更稳
- 它不需要提前知道机器型号，只需要能看到当前 CPU 数和实时 load

影响边界：

- 停止并删除容器后，`stress-ng` 进程会随容器一起退出
- 不会残留宿主机后台进程
- 可能残留 Docker 镜像和构建缓存，但它们只占磁盘，不持续消耗 CPU、内存或网络

控制逻辑：

- `load1 < 15`：明显加压
- `15 <= load1 <= 30`：围绕 `20` 小幅调节，减少抖动
- `load1 > 30`：主动减压

重要说明：

- 这会显著降低机器可用性，尤其是 `1C1G` 节点，SSH 和业务容器可能明显卡顿
- 我不能对所有内核调度场景做绝对数学保证，但这个自适应策略已经是面向你这个目标的激进配置
