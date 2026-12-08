# Lua 静态检查（改完代码先跑这一步）

DST 的 Lua 是编译进 exe 的，机器上通常没有独立解释器，所以"写完先跑一下看有没有语法错"
这件事在 DST 开发里没有现成手段。等进游戏才发现，代价是一次完整启动 + 崩溃 + 看日志 + 改 + 再启动。

这里两个脚本，零依赖（纯 Python 3 标准库），覆盖实际开发里 90% 的低级错误。

---

## 分工

| 脚本 | 依赖 | 查什么 |
|------|------|--------|
| `scripts/lua_lint.py` | 无 | 块配平、括号配平、冒号误用 —— **首选** |
| `scripts/lua_check.py` | `lupa`（LuaJIT 绑定） | 真语法树，最准；但 pip 装不上就用不了 |

`lupa` 在部分网络环境下 `pip install lupa` 直接报 `No matching distribution found`，
所以默认用 `lua_lint.py`，它不依赖任何东西。

---

## 用法

```bash
# 单个文件
python scripts/lua_lint.py path/to/modmain.lua

# 一次查多个（推荐：提交前全量跑）
python scripts/lua_lint.py path/to/modmain.lua path/to/scripts/hspace/*.lua

# 退出码 0 = 全过，1 = 有问题（可直接串进 CI / pre-commit）
```

输出：

```
[ok]   modmain.lua  块配平正常
[FAIL] scripts/hspace/datastore.lua
  冒号后不是方法调用: ':GetRechargeTime' 后面是 '~' @ line 141
```

---

## 规则清单

### 1. 块配平

`function` / `if` / `for` / `while` / `repeat` / 独立 `do` ↔ `end` / `until`

注意：`for ... do` 和 `while ... do` 里的 `do` **不额外计一层**。
写这个检查时踩过——不区分的话每个 for 都多算一层，满屏"未闭合"。

### 2. 括号与字符串配平

`()` `{}` `[]` 是否配对、字符串和长括号 `[[ ]]` 是否闭合。
检查前先剥掉注释和字符串内容，避免 `"--[[ ]]"` 这类误判。

### 3. 冒号后必须是方法调用（最容易漏的一类）

```
obj:Method(args)     OK
obj:Method "str"     OK
obj:Method {tbl}     OK
obj:Method ~= nil    FAIL  function arguments expected near '~='
```

冒号是语法糖，后面强制要参数列表。判空、比较一律用点：`obj.Method ~= nil`。

**这一条是 hslot v3.8.14 崩溃的直接原因**（见 `pitfalls.md` #59）：
块配平、括号、字符串三项全过，仍然是一个 `:GetRechargeTime ~= nil` 让整个 mod 加载失败。

---

## 查不出来的（必须靠真跑）

- 运行时才有的 nil 索引、类型不符
- DST API 签名错误（参数个数对但语义错）
- 作用域陷阱：`local function` 声明在闭包之后 → 闭包里变全局 nil（`pitfalls.md` #60）
- `require` 环境差异：模块不在 modmain env，`AddModRPCHandler` 等包装函数不可见（`pitfalls.md` #61）
- 表字段拼写错误

正确姿势是两步都做：**静态检查 → 进游戏 → 读 `client_log.txt`**。

---

## 推荐工作流

1. 写完/改完一批 Lua → `python scripts/lua_lint.py <files>`
2. 有 FAIL 先全修掉，别急着看运行时
3. 进游戏，出问题走 `references/client-log-triage.md`（`scripts/log_triage.py`）
4. 崩溃日志里的 `[string "..."]:N` 行号直接对应磁盘文件，可精确定位
5. 修完把新坑补进 `references/pitfalls.md`

---

## 真实案例：检查没覆盖到会怎样

hslot v3.8.14 的症状是"开游戏就崩"，日志只有 94KB：

```
error loading module 'hspace/datastore' from file '...':
	[...]:141: function arguments expected near '~='
...
Disabling hslot (H-无限格子) because it had an error.
```

当时代码自查做了三件事，全部通过：块配平、括号配平、字符串闭合。

漏掉的正是第 3 条规则。补上后同一份代码立刻报出来：

```
冒号后不是方法调用: ':GetRechargeTime' 后面是 '~' @ line 141
```

教训：**结构检查过 ≠ 语法正确**。
