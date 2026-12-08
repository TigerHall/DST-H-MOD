# dst-mod-engineering 参考（外部知识库）

- 来源：<https://github.com/Zechariah0121/dst-mod-engineering>
- 快照版本：`v2026.12.06.2`，核验游戏版本 765779（2026-12-08 取用）
- 许可：原仓库为**非商业 LICENSE**；本目录只保留关键脚本作为本地参考，勿随商业分发，引用时保留出处。

## 为什么吸纳

它的「验证等级」表与本专家包 2.1.0 的 `verification-ladder.md` 同源；不同点是它带**可运行的 Windows 隔离无头专服测试器**，补齐了我们此前只到模板的缺口。

## 关键结论（已在本机实测）

1. **无头专服不需要 Klei token**：必须加 `-offline` 启动参数，cluster 用
   `lan_only_cluster = true` / `offline_cluster = true`，server.ini 用 `dedicated_lan_server = true`。
   只写 `offline_mode = true` 仍会 `E_INVALID_TOKEN`。
   启动工作目录必须是游戏 `bin64`，否则加载不到 `scripts/main.lua`。
2. **隔离测试器**：`dst_modtest.py`（本目录快照）会把指定 mod 源码快照成唯一名字的副本放进游戏 `mods/`，
   写独立 cluster，跑断言，结束清理；证据留在 `--out/<run_id>/`。
   ```bash
   python 参考代码/dst_modtest.py "<mod 源码目录>" \
     --dst "C:/Program Files (x86)/Steam/steamapps/common/Don't Starve Together" \
     --out ".workbuddy/tmp/dme_evidence" --script "<行为脚本.lua>" --timeout 180 --quiet
   ```
3. **行为脚本契约**：`TEST.After(秒, fn)` 捕获错误，`TEST.Fail(reason)` 显式失败，
   所有断言结束后**必须** `TEST.Done(detail)`；只有本轮 run_id 的 READY/DONE 且无错误才判 PASS。
4. **实测 hslot 160 格**（证据 `.workbuddy/tmp/dme_evidence/441e31b8.../`）：
   - `MAXITEMSLOTS=160`、`numslots=160`、`replica_numslots=160`，填满 160 格服务端耗时约 0.000s；
   - **问题不在容量或 Lua 逻辑**：`container_classified.lua:1057` 按全局 `containers.MAXITEMSLOTS`
     给**每个**容器建 `net_entity` 并注册 dirty 监听；对照 backpack 的 8 槽池，hslot 池为 160（20×）。
     全局抬高上限让所有容器的复制结构一起膨胀，这才是客户端卡顿/延迟的来源。
5. 无头 nosound/nullrenderer **不能证明**客户端贴图、动画、声音、UI 与预测；这部分仍需独立客户端实测。

## 相关原始路径（远端仓库）

- `references/testing-release.md` — 验证等级、专服测试、TEST 契约、同步发布
- `scripts/dst_modtest.py` — 隔离无头专服测试器（本目录已留快照）
- `scripts/check_api.py` — Lua 语法 / Component / Replica 直接调用声明检查
- `SKILL.md` — 知识库导航与工作顺序

完整仓库已由用户下载到 `参考代码/dst-mod-engineering-main/`（67MB，589 文件，已加入 `.gitignore`）；
需要全文时直接查该目录，或按上方 URL 重新获取。专家团 2.2.0 已吸收其中的地图图标与选点契约
（`references/map-markers-and-selection.md`）。
