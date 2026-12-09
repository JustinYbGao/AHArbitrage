# AHArbitrage 商人套利

面向美服《魔兽世界：永恒》（WoW: Forever）1.60.1，TOC 接口号为 `16001`。插件读取游戏内拍卖行快照，用 NPC 收购价找出预计净利为正的记录。中文面板适用于英文客户端，物品名跟随游戏语言。

## 安装

1. 在战网中选择《魔兽世界：永恒》，从齿轮菜单选择「在访达中显示」或「在资源管理器中显示」。
2. 把整个 `AHArbitrage` 文件夹复制到游戏安装目录下的 `_forever_/Interface/AddOns/`。确保最终路径是 `_forever_/Interface/AddOns/AHArbitrage/AHArbitrage.toc`，并保留同目录的 Lua 文件和 `Fonts` 文件夹。
3. 启动或重启游戏，在角色选择页的「插件」列表里启用 `AHArbitrage`。已加载插件后替换 Lua 文件，可以在游戏里输入 `/reload`。

## 使用

1. 与拍卖师交谈，输入 `/aha` 或 `/aharbitrage`，点击「扫描拍卖行」。
2. 默认按每条记录的总利润由高到低排序。点击「数量」或「总利润」可改变排序，再点一次切换方向。输入最低利润（铜币）并按回车，可筛选当前快照。顶部汇总的是筛选后记录的件数、总成本和预计净利。
3. 点击物品行会选中面板底部的物品名。用 ⌘C（Mac）或 Ctrl+C（Windows）复制，按 Esc 关闭面板；如果输入框仍有焦点，第一次 Esc 会先退出输入框。回到原生拍卖行粘贴名称并搜索。核对物品变体、数量、最终一口价和卖家后自行买入，从邮箱取货，再手动卖给 NPC。
4. 对可堆叠商品，原生拍卖行按数量和当前报价撮合。在确认前，用结算总价重新核算利润。快照的单条记录及其数量只代表扫描时的供应，可能由多个卖家或价格相同的商品组成。

### 价格怎么算

整组预计净利 = NPC 单件收购价 × 快照数量 − 快照整组一口价。比如 10 件物品的整组一口价是 6 银，NPC 每件收购价为 1 银，预计净利就是 4 银。计算用整数铜币，表里的 AH 均价四舍五入到铜币，仅供对照。利润率是预计净利除以整组买入成本。

插件筛掉没有一口价、无利润、NPC 不收购和能识别为当前角色自有的记录。卖家字段可能为空。物品售价会异步读取，仍缺数据的记录会跳过并计数。

### 扫描频率

每次点击只发一个快照请求。客户端的拍卖行系统就绪后才发送，插件会记录请求时间并等待 15 分钟后才允许下一次全量请求。服务器还会对同账号的全量扫描限流。刚用 Auctionator 或其他插件全扫过时，可能要等服务器冷却后再尝试。请求 30 秒无响应会结束等待，关闭拍卖行也会结束本次扫描。已有结果会保留到下次扫描成功或重载界面，快照时间显示在面板上方。扫描为只读，交易由玩家在游戏原生界面完成。

## 验证与排查

### 游戏内检查

1. 在聊天栏输入 `/dump GetBuildInfo()`，核对版本和第 4 个值 `16001`。再输入 `/dump type(C_AuctionHouse.ReplicateItems), type(C_AuctionHouse.GetReplicateItemInfo), type(C_Item.RequestLoadItemDataByID)`，预期都显示 `function`。
2. 打开拍卖行和插件，执行一次全量扫描。观察状态从等待快照变为扫描完成。没有正利润记录时，汇总会显示 0 条。
3. 如果有结果，检查其中一条多件记录的整组一口价和利润公式。点列标题切换排序，输入高于该记录利润的铜币数值并按回车，确认记录被筛掉。点击仍可见的物品，确认能复制名称并在原生搜索中核对。测试可以在买入确认前结束。
4. 扫描完成后立刻再点一次，预期显示冷却提示。冷却后的第一次扫描途中关闭拍卖行，预期显示扫描已结束。如果有 Lua 报错，用 `/console scriptErrors 1`、`/reload` 后复现并记录报错及客户端版本。

### 本地模拟测试

在项目目录下用 Lua 5.1 执行：

```sh
luac -p Scanner.lua Panel.lua
lua tests/scanner.lua
lua tests/panel.lua
```

覆盖整组价格、异步物品数据、扫描节流和超时、关闭取消、空快照、排序、筛选、翻页和手动物品搜索。模拟测试不会连接游戏。本机只找到了 `_forever_` 的插件与字体目录，安装目录内没有游戏程序，尚待在游戏内核对实时数据和面板显示。

## 兼容性依据

- 本机 `_forever_` 中的 Auctionator 357 和 Questie Forever TOC 均声明了 `16001`。Auctionator 的发布记录列出对应的 Forever 版本 1.60.1。[Auctionator 发布记录](https://addons.wago.io/addons/auctionator/versions?stability=stable)
- Forever 的拍卖行接口确认了 `C_AuctionHouse.ReplicateItems()` 和 `REPLICATE_ITEM_LIST_UPDATE`。读取从索引 0 开始，`GetReplicateItemInfo` 第 3、10、17 项分别为数量、一口价和物品 ID。整组口径参考本机 Auctionator 的全量扫描代码，它用一口价除以数量得到单件价格。[Forever 拍卖行接口](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua)
- 售价取 `C_Item.GetItemInfo` 第 11 项，并使用 `C_Item.RequestLoadItemDataByID` 与 `ITEM_DATA_LOAD_RESULT` 等待物品缓存。插件可以独立运行。[Forever 物品接口](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua)
- 中文界面使用 Noto Sans SC Regular 字体子集，SIL Open Font License 随字体放在 `Fonts/OFL.txt`。[字体上游](https://github.com/google/fonts/tree/main/ofl/notosanssc)
