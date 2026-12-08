-- 隔离测试集群：只启用 hslot（格子优化），配置走 modinfo.lua 默认值
return {
  ["hslot"] = {
    enabled = true,
    configuration_options = {},
  },
}
