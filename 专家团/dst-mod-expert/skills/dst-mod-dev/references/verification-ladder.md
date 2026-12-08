# 验证等级（Evidence Ladder）

> 阶梯表源自 [dst-mod-engineering](https://github.com/Zechariah0121/dst-mod-engineering)
> `references/testing-release.md`（v2026.12.06.2，非商业许可），DST 落地与命令细节按本项目实测补充。

先看改动是否解决实际开发问题、实现是否容易理解和维护，再按改变的行为选择检查。
已有证据覆盖正常入口与关键边界后即可交付；新增检查应解决具体疑点。模型试做的通过率只描述该批任务，
不能代替对实现质量的判断，也无需为追求分数反复换提示或重跑。

## 证据阶梯

| 证据 | 能证明 | 不能替代 |
|---|---|---|
| 当前版源码 | 定义、调用链、端别与契约 | 引擎实际行为、用户配置 |
| Lua 语法/静态资源清单 | 可解析、声明/路径/结构等局部性质 | API 签名、客户端结果 |
| 独立 Lua 合约（含 stub） | 被模拟对象下的逻辑 | 真实引擎、复制、渲染 |
| 专服启动 | 此配置加载/世界初始化路径 | 没触发的 prefab 或功能 |
| 专服定向行为 | 实际服务器断言通过 | 真实客户端输入/UI/预测/音频 |
| 独立客户端 + 主机/专服 | 实际复制、动作、交互 | 未测 Mod 组合、未测资源 |
| 客户端视觉/听感 | 测过的外观、pivot、声音效果 | 所有分辨率、所有设备 |

存档测试需实际保存并重启同一隔离存档；手调 `OnSave`/`OnLoad` 只算合约检查。记录玩家生成方式，
合成实体不能代替真人重连。死亡/SG 测试先确认演员已激活、未睡眠、出生无敌已处理且满足死亡条件，
排除测试夹具错误。

## DST 落地映射

| 等级 | 本专家的做法 | 产出证据 |
|---|---|---|
| 源码 | `参考代码/官方源码/`（引用前先跑 `scripts/update_official_source.py` 确认版本） | 函数名/调用链/端别（ismastersim） |
| 静态 | `scripts/lua_lint.py` + 资源清单（PrefabFiles / Assets / anim*.zip / tex/xml 路径） | 可解析、声明完整；**不声称** API 正确 |
| Lua 合约 | stub `TheWorld` / `TheSim` / `container` 跑纯逻辑（排序、修复、阈值） | 仅「模拟对象下逻辑成立」 |
| 专服启动 | 无头 `dontstarve_dedicated_server_nullrenderer_x64.exe -console -cluster <cluster> -shard Master` | `Loading mod: ... Version:` 与磁盘一致、无 LUA ERROR、世界初始化完成 |
| 专服定向行为 | 在 `-console` 里跑固定命令脚本（`c_spawn` / `c_give` / `c_sel().components` / `print` / `c_save` / `c_shutdown`） | 服务器断言日志；**不声称**客户端 UI/预测/音频 |
| 客户端 + 专服 | 独立客户端 `dontstarve_steam_x64.exe` 连入本地专服，真人/脚本化动作 | 实际复制、动作、交互 |
| 视觉/听感 | 进游戏看/听，截图或录音，注明分辨率与设备 | 只覆盖测过的配置 |

**选级原则**：按改动行为选「最低足够」的一级，覆盖正常入口 + 关键边界即可交付。

- 改纯排序/数值规则 → 合约级即可，别为了凑证据去起服。
- 改 prefab 注册 / 资源路径 → 至少专服启动级。
- 改服务端 RPC / 存档 → 专服定向行为 + 实际保存重启隔离存档。
- 改 UI / 操作手感 → 独立客户端 + 专服，必要时补视觉/听感。
- 报「崩溃/不生效」→ 先 `scripts/log_triage.py` 核对日志 `Version:` 与磁盘一致，别修已修复的旧 bug。

## 无头专服与固定脚本（模板见 scripts/）

模板：`scripts/dedicated_test_template.bat`（Windows）、`scripts/dedicated_test_template.sh`（Linux）、
`scripts/dedicated_test_commands.txt`（控制台命令清单）。

- 无头：`nullrenderer(_x64)` + `-console -cluster <cluster> -shard Master`；日志在
  `<storage_root>/<cluster>/Master/server_log.txt`（Caves 同理）。
- 脚本化命令：Linux 可用 `tail -n 0 -f scripts/dedicated_test_commands.txt | ./dontstarve_dedicated_server_nullrenderer_x64 ...`
  把「启动后新追加」的固定命令喂给 `-console`；Windows 下 stdin 管道是否可用**必须先实测**，
  不行就在控制台窗口逐行粘贴 `scripts/dedicated_test_commands.txt`。
- 隔离：只复制/新建一份 **cluster 配置与存档根**做测试；`~/Documents/Klei/DoNotStarveTogether/` 只读，不得写/移/删。
  mod 本体走游戏 `mods/`（本仓库已用 junction 联接，见 `setup-junctions.ps1`）。
- 收尾用 `c_save()` / `c_shutdown()`（官方 `consolecommands.lua`：`c_shutdown(save)` 默认保存，`false` 不保存）；
  强杀只作最后手段，可能损坏存档。
