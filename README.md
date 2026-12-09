# AHArbitrage 商人套利与分解套利

面向美服《魔兽世界：永恒》（WoW: Forever）1.60.1，TOC 接口号为 `16001`。插件从同一份游戏内拍卖行快照估算卖给 NPC 和分解装备后卖材料的利润。中文面板适用于英文客户端，物品名跟随游戏语言。

## 安装

1. 在战网中选择《魔兽世界：永恒》，从齿轮菜单选择「在访达中显示」或「在资源管理器中显示」。
2. 把整个 `AHArbitrage` 文件夹复制到游戏安装目录下的 `_forever_/Interface/AddOns/`。确保最终路径是 `_forever_/Interface/AddOns/AHArbitrage/AHArbitrage.toc`，并保留同目录的 Lua 文件和 `Fonts` 文件夹。
3. 启动或重启游戏，在角色选择页的「插件」列表里启用 `AHArbitrage`。已加载插件后替换 Lua 文件，可以在游戏里输入 `/reload`。

## 使用

1. 与拍卖师交谈，输入 `/aha` 或 `/aharbitrage`，点击「扫描拍卖行」。
2. 默认按每条记录的总利润由高到低排序。点击「数量」或「总利润」可改变排序，再点一次切换方向。输入最低利润（铜币）并按回车，可筛选当前快照。顶部汇总的是筛选后记录的件数、总成本和预计净利。
3. 点击物品行会选中面板底部的物品名。用 ⌘C（Mac）或 Ctrl+C（Windows）复制，按 Esc 关闭面板；如果输入框仍有焦点，第一次 Esc 会先退出输入框。回到原生拍卖行粘贴名称并搜索。核对物品变体、数量、最终一口价和卖家后自行买入，从邮箱取货，再手动卖给 NPC。
4. 对可堆叠商品，原生拍卖行按数量和当前报价撮合。在确认前，用结算总价重新核算利润。快照的单条记录及其数量只代表扫描时的供应，可能由多个卖家或价格相同的商品组成。

### 分解套利

点击面板顶部的「分解套利」。它沿用刚才的扫描，显示装备整组买入价、单件和整组材料净值、预计净利润和利润率。点装备行查看**每分解一件的税前和税后期望**。鼠标悬停可看每种材料的掉率、掉落数量范围、每次分解的期望数量和对应的税前价值。默认列出预计盈利的挂单。最低利润填 0 时，点「显示全部估算」也能查看打平或亏损的挂单。

确认材料当前价格与装备可分解性后，自行买入装备，在背包里用附魔专业的「分解」，再手动上架材料。期望金币来自材料卖出后的估价。

整组材料净值 = 装备数量 × Σ（材料掉率 × 掉落时的平均数量 × 同一快照中该材料的最低单价）× 95%。预计净利为整组材料净值减整组一口价。这里使用阵营拍卖行 5% 的成功成交抽成，实际成交价、重挂损失和中立拍卖行费率会影响结果。

例如某绿装有 80% 概率出 1–2 个奇异之尘（假设每个 1 银），有 20% 概率出 1–2 个次级魔法精华（假设每个 2 银）。税前期望是 1 银 80 铜，扣抽成后是 1 银 71 铜。以 1 银买入时，预计净赚 71 铜。

分解档位按装备物品等级、品质以及武器或护甲分类。产出数量与概率以经典数据为估算基线，并纳入已有的永恒服低级绿武器产出修正。物品等级 5–15 的蓝装、已知不可分解或拥有特殊分解产物的装备会被跳过。护甲和武器以已知且可卖给 NPC 的装备为筛选范围。任意一种预计产物在当前快照中缺少报价时，该挂单会被略过并计数。面板按基础分解产出计算，实际结果会波动，营火装置加成如 Arcane Salvager 生效时会改变实际产出。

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
5. 扫描结束后切到「分解套利」，检查时间仍是同一份快照。点一条装备查看税前和税后期望，悬停看材料贡献，并和原生拍卖行的材料最低挂价对照。若没有盈利记录，试用「显示全部估算」并查看底部缺材料报价的计数。

### 本地模拟测试

在项目目录下用 Lua 5.1 执行：

```sh
luac -p DisenchantData.lua Disenchant.lua Scanner.lua Panel.lua
lua tests/scanner.lua
lua tests/panel.lua
```

覆盖异步物品数据、整组价格、扫描节流和超时、关闭取消、空快照、最低材料报价、分解资格和净值计算，以及两种策略间的切换、排序、筛选、翻页和手动物品搜索。本机只找到了 `_forever_` 的插件与字体目录，安装目录内没有游戏程序，尚待在游戏内核对实时数据、实际分解结果和面板显示。

## 兼容性依据

- 本机 `_forever_` 中的 Auctionator 357 和 Questie Forever TOC 均声明了 `16001`。Auctionator 的发布记录列出对应的 Forever 版本 1.60.1。[Auctionator 发布记录](https://addons.wago.io/addons/auctionator/versions?stability=stable)
- Forever 的拍卖行接口确认了 `C_AuctionHouse.ReplicateItems()` 和 `REPLICATE_ITEM_LIST_UPDATE`。读取从索引 0 开始，`GetReplicateItemInfo` 第 3、10、17 项分别为数量、一口价和物品 ID。整组口径参考本机 Auctionator 的全量扫描代码，它用一口价除以数量得到单件价格。[Forever 拍卖行接口](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua)
- 售价取 `C_Item.GetItemInfo` 第 11 项，并使用 `C_Item.RequestLoadItemDataByID` 与 `ITEM_DATA_LOAD_RESULT` 等待物品缓存。插件可以独立运行。[Forever 物品接口](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua)
- 分解档位、基础产出估算表和装备排除名单来自 APGM82 的 DisenchantForever，按 MIT 条款随附 `DisenchantData.LICENSE.txt`。排除名单对应客户端构建 1.60.1.71309。物品等级 21–30 绿武器的强效魔法精华修正来自 CraftShuffle 的永恒服发布说明。[DisenchantForever 数据版本](https://github.com/APGM82/DisenchantForever/tree/97276233877110f4c6022e8ff9fb8b5e2efc0d1f) · [CraftShuffle 修正记录](https://www.curseforge.com/wow/addons/craftshuffle-forever/files/9253612)
- 中文界面使用 Noto Sans SC Regular 字体子集，SIL Open Font License 随字体放在 `Fonts/OFL.txt`。[字体上游](https://github.com/google/fonts/tree/main/ofl/notosanssc)
