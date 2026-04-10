# loadkeeper

`loadkeeper` 是一个纯容器内的轻量保活方案。

目标不是把宿主机长期打满，而是避免机器长期过度空闲，同时把风险控制在比高负载压测更低的范围内。

设计原则：

- 不挂载宿主机目录
- 不使用 `privileged`
- 不修改宿主机内核参数
- 不创建宿主机系统服务
- 删除容器后，持续负载立即消失

当前默认策略是“防回收模式”：

- 启动时识别容器可见 CPU 数和架构
- 周期性读取 `/proc/loadavg`
- 通过 `stress-ng --cpu` 动态调节少量 CPU worker
- 默认只维持轻到中等的活跃度，不再追求高负载

默认环境变量：

- `TARGET_LOAD=3`
- `LOWER_LOAD_BOUND=1`
- `UPPER_LOAD_BOUND=6`
- `CHECK_INTERVAL=30`
- `MIN_CPU_WORKERS=1`
- `MAX_CPU_WORKERS=16`
- `WORKER_STEP_MULTIPLIER=1`
- `VM_WORKERS=0`
- `HDD_WORKERS=0`
- `MATRIX_WORKERS=0`

默认控制逻辑：

- `load1 < 1`：加一点压力
- `1 <= load1 <= 6`：小幅调节
- `load1 > 6`：减压

影响边界：

- 停止并删除容器后，`stress-ng` 进程会随容器一起退出
- 不会残留宿主机后台进程
- 可能残留 Docker 镜像和构建缓存，但它们只占磁盘，不持续消耗 CPU、内存或网络

重要说明：

- 这不是 Oracle 官方认可的“防回收保证方案”
- 它只能降低“长期完全空闲”的风险，不能替代真实业务负载
- 如果你有真实服务、定时任务或正常网络流量，优先使用真实工作负载而不是单纯施压
