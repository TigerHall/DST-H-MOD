# DST 崩溃日志排查：只读 · 两处日志 · 最近一次报错

## ⛔ 只读原则（最重要）

`%USERPROFILE%\Documents\Klei\DoNotStarveTogether\` 是 DST 的**用户数据 / 存档根目录**
（截图里能看到 `client_log.txt`、`backup\`、`<userid>\` 存档目录、`*.dmp` 等）。
排查 MOD 问题时**只允许读取**，绝不写入、修改、移动、删除其中任何文件：

- `<userid>\Cluster_N\` 是存档本体，动了会毁档
- `backup\client_log\` 里的归档日志往往是**唯一的崩溃证据**，不要"顺手清理"
- 不要重命名、不要往日志里写调试信息、不要执行 `!log-reader.exe` 去改文件（它只是查看工具）
- 结论写到项目自己的 `.workbuddy/memory/` 或代码注释里，**不写回 DST 目录**

> 用户明确要求过：以只读方式查看这个目录下的报错或相关信息来排查 MOD 问题。

### 目录速查（全部只读）

| 路径 | 用途 / 排查价值 |
|------|----------------|
| `client_log.txt` | **当前客户端日志**；本地 listen server 的服务端日志也混在这里（`PopulateWorld` / `SpawnSaveRecord` 堆栈） |
| `backup\client_log\client_log_<时间戳>.txt` | **归档日志（重点）**：DST 启动时把上一份日志搬到这里，报错经常只在这一份里 |
| `client_log.cr.txt` | 上次崩溃残留 |
| `master_server_log.txt` / `caves_server_log.txt` | 本地世界地上/洞穴日志 |
| `<userid>\Cluster_N\Master|Caves\server_log.txt` | 专用服务器 / 存档世界日志 |
| `*_chat_log.txt` | 聊天记录，一般不用于崩溃排查 |
| `donotstarvetogether_client.dmp` | 崩溃转储；Lua 报错一般不用看 |
| `cached_mod_manifests\`, `motd_cache\`, `banned_mods.txt` | 缓存 / 配置，排查价值低 |
| `<userid>\Cluster_N\...` | **存档本体，绝不改动** |

## 核心原则（两个「不是一回事」）

1. **用户贴过来的堆栈 ≠ 当前错误。**
   `client_log.txt` 是单进程追加日志，一次进程里可以反复「回主菜单 → 重进世界」；
   `[MM:SS]` 是**进程内相对时间**，不是墙上时钟，且不会在每次进世界时归零。
   同一份日志里往往同时躺着改代码前的旧崩溃和改代码后的新错误。

2. **当前 `client_log.txt` ≠ 唯一的日志文件。**
   截图里同时出现 `client_log.txt`（刚刚）和 `client_log_2026-11-15-08-31-38.txt`（3 分钟前）
   就是典型的**两处日志**：后者在 `backup\client_log\` 归档目录里。
   用户贴的堆栈可能来自归档文件，而当前日志已经是新一轮干净的会话。

> 铁律：① **两个位置都扫**；② 在每个文件里按时间戳找**最近的报错**
> （不是「最后一轮会话里有没有报错」）；③ 全程只读。
>
> 反例（本项目真实踩过）：只切「最后一轮会话」会漏掉上一轮的报错 ——
> 3.5.3 的 `BODYDEPTH` 崩溃在 `[00:14:05]`，而最后一轮加载锚点是 `[00:14:11]`，
> 直接被排除掉。

## 三步流程

### 第 1 步：两个日志位置一起扫（首选跑脚本）

```bash
python scripts/log_triage.py --all-logs            # 首选：当前 + 归档日志一起扫，各报最近错误
python scripts/log_triage.py --list-logs           # 列出所有候选日志及修改时间/大小
python scripts/log_triage.py                      # 当前日志全文，最新报错优先
python scripts/log_triage.py --log <path>          # 看某个归档/服务器日志的完整堆栈
python scripts/log_triage.py --pattern BODYDEPTH   # 只找含该关键词的报错
python scripts/log_triage.py --session             # 只看最后一轮会话（一般不需要）
```

脚本会列出每个文件的「最近一轮加载锚点 + 报错数 + 最近一条报错」，
并给每个报错标注**所属会话的 mod 版本**，方便做第 3 步交叉验证。

### 第 2 步：找最近的报错，不要从头 grep

会话锚点（用来判断版本和会话轮次，不是用来截断搜索范围）：

```
Fontend-Loading mod: <name> Version:<x.y.z>     ← 回主菜单 / 前端加载
Loading mod: <name> Version:<x.y.z>             ← 真正进世界，服务端 mod 加载
```

不用脚本时的手工顺序：

1. 先拿总行数（`wc -l`），用 `Read(offset=总行数-120)` 看**文件尾部**——最近发生的事都在尾部。
2. 用 `Grep` 搜 `LUA ERROR|\[string |not declared|wrong number|attempt to` 拿到**全部命中行号**。
   ⚠️ `Grep` 默认从头返回，命中多时要用 `offset` 翻到后面，别只看前 60 条。
3. 从命中行号里挑**时间戳最大**的，再 `Read(offset=命中行-20, limit=±40)` 读完整堆栈。
4. 报错块通常从 `[MM:SS]: [string "..."]:NNN: <msg>` 开始，紧跟 `LUA ERROR stack traceback:`，
   下面是 `=[C]:-1` / `scripts/...` / `../mods/...` 调用链；Insight 会把同一条重复打印 3 次，
   去重后再判断（脚本已按错误消息归一化去重，并跳过 Insight 里裸的 `LUA ERROR` 行）。

### 第 3 步：交叉验证，确认报错对应的是当前磁盘代码

| 检查项 | 做法 | 不一致意味着 |
|--------|------|-------------|
| **版本号** | 日志 `Version:x.y.z` vs 磁盘 `modinfo.lua` 的 `version` | 游戏没重启，还在跑旧版 |
| **行号** | 堆栈 `../mods/xxx/y.lua:NNN` vs 磁盘文件当前同一函数的行号 | 贴的是旧日志 / 进程加载的是旧代码 |
| **是否复现** | 搜该错误全文出现次数，看是否**只集中在最早那个时间段/旧文件** | 只出现在旧时段 = 已经修好了 |
| **mod 目录** | 本地 mod 是否真用 Junction 指向项目源（`Get-Item ... | Select LinkType,Target`） | 改了 GitHub 但游戏读的是另一份副本 |

改 Lua / `modinfo.lua` 后**必须完全退出游戏客户端再启动**：mod 脚本 `require` 一次后进
`package.loaded` 缓存，退出世界回主菜单重进不保证重新加载；`container_classified` 之类
netvar 池更是在世界加载 spawn 时就固化了。

## 实战案例（hslot 2026-11-15）

用户反复贴同一段 `container_classified.lua:15 wrong number of arguments to 'insert'`
（3.5.2 时段），但报错分布在**两个日志文件**里：

| 文件 | 时间 | 内容 | 判断 |
|------|------|------|------|
| 归档 `...08-31-38.txt` | `[00:01:21]` | `:15` 槽位池耗尽，堆栈 `hslot_container.lua:126/:44` | 旧代码行号（新版 142/60） |
| 同上 | `[00:12:27]` | `hslot Version:3.5.3` | 重启加载新版，之后**再无 `:15`** → 修复生效 |
| 同上 | `[00:14:05]` | `hslot_vault_list.lua:130: variable 'BODYDEPTH' is not declared` | 当时的真正新错误 |
| 当前 `client_log.txt` | `[00:00:45]` | `hslot Version:3.5.4` | 又一次重启 |
| 同上 | `[00:02:44]` | `modmain.lua:1470: attempt to call method 'IsValid' (a nil value)` | 最新错误：Widget 没有 `IsValid()` |

结论：只看当前 `client_log.txt` 会漏掉归档里的旧错误；只看用户贴的堆栈会一直修已修好的
bug。用 `--all-logs` 一次性拿到两个文件各自最近的报错，再按版本号和行号定位当前该修哪一个。

## 常见干扰

- DST 启动会把上一份 `client_log.txt` 归档到 `backup\client_log\`，所以**同一时刻总有两个值得看的日志**。
- `[MM:SS]` 是进程相对时间，不能当墙上时间；判断「日志是不是刚写的」用文件 `LastWriteTime`。
- Insight（workshop-2189004162）会把一条 LUA ERROR 重复输出 3 次（含 `Title/Text` 段），别误判成 3 个 bug。
- 崩溃发生在 `PopulateWorld` 读档阶段时，存档通常未被改写，修好后直接进原档即可。
- 用户描述的动作（「打开蓝眼空间」）和堆栈所在阶段（读档生成容器 / `CloseContainerWidget`）可能不一致，
  以堆栈的调用链为准。
