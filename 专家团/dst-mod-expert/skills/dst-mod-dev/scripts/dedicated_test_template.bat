@echo off
rem ============================================================
rem DST 无头专服启动模板（Windows）
rem 用途：验证「专服启动」级证据 —— mod 加载 / 世界初始化路径
rem 用法：按实际环境改下面 4 个变量；双引号不要去掉
rem 注意：storage_root 下放隔离的 cluster 配置与存档，绝不写用户真实存档目录
rem ============================================================
set "DST_BIN=C:\Program Files (x86)\Steam\steamapps\common\Don't Starve Together\bin64"
set "STORAGE=C:\DST_TEST_ROOT"
set "CLUSTER=DST_TEST"
set "SHARD=Master"

if not exist "%STORAGE%\%CLUSTER%\%SHARD%" mkdir "%STORAGE%\%CLUSTER%\%SHARD%"

echo [verify] starting %SHARD% cluster=%CLUSTER% storage=%STORAGE%
"%DST_BIN%\dontstarve_dedicated_server_nullrenderer_x64.exe" -console -cluster "%CLUSTER%" -shard "%SHARD%" -persistent_storage_root "%STORAGE%"

rem 服务器退出后查日志（人工核对版本号与 LUA ERROR）
echo [verify] -- Loading mod / LUA ERROR --
type "%STORAGE%\%CLUSTER%\%SHARD%\server_log.txt" 2^>nul | findstr /I "Loading mod LUA ERROR"
