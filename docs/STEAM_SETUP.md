# Steamworks 提交指南 · 远望交易室 / Farview Trading Floor v1.0.0

## 商店展示

《远望交易室》是一款 16-bit 像素风的单机交易与经营模拟游戏。从首单和种子专户起步，考取执照、组织团队，并带领自己的基金穿越流动性危机。

建议 Steam 标签为 **Simulation / Strategy / Management / Pixel Graphics / Economy**。商店截图覆盖标题页、交易室、业绩预告、工坊、执照、工作室、立绘与战报。[截图目录](screenshots/)

## 构建与 SteamPipe

1. 完成 Steamworks 注册，填写身份、收款和税务信息，购买 $100 USD（或当地等值）的 Steam Direct 应用额度，再创建应用及 Windows x64 Depot。[Steam Direct](https://partner.steamgames.com/doc/gettingstarted/appfee)
2. 安装 Godot 4.7.2 导出模板。运行 `bash tools/export_release.sh /Applications/Godot.app/Contents/MacOS/Godot /tmp/sma_release`，可在末尾加 `--with-linux`。审核候选使用 Windows x64 包。将该 zip 解压至 `tools/steam/content/win/` 的根目录，保留 EXE 与许可证。
3. 复制 [app_build.vdf](../tools/steam/app_build.vdf) 和 [depot_build_win.vdf](../tools/steam/depot_build_win.vdf) 到你的 Steamworks SDK 构建工作目录，复制 `content/win/` 到同级位置。把两份模板中的 `YOUR_APP_ID` / `YOUR_DEPOT_ID` 替换为已分配的数字。
4. 运行 `steamcmd +login YOUR_BUILD_ACCOUNT +run_app_build /absolute/path/app_build.vdf +quit`。凭据和 Steam Guard 验证通过 SteamCMD 管理。模板首次上传不会自动向玩家发布构建。[SteamPipe 上传文档](https://partner.steamgames.com/doc/sdk/uploading)
5. 在 Steamworks 中设置 Windows 启动项为包根目录的 `StockMarketAcademy_v1.0.0.exe`、工作目录为安装根目录，确认测试包能取得该 Depot。将上传结果分配给私有测试分支，在 Steam 客户端安装并核验。审核状态及发布由有权限的账号完成。

当前构建可以通过 SteamPipe 分发和从 Steam 客户端启动。Steam Auto-Cloud 可通过后台配置独立启用。游戏内 Steam 成就和 Steam 语言需要装配 GodotSteam 并用真实 App ID 验证后再作为商店功能列出。

## Steam Auto-Cloud

启用 Cloud 配额后，创建 Windows `[Cross-Platform]` 根路径，以同一个逻辑根的覆盖规则配对其他系统。路径使用下表，匹配 `*.json`、关闭递归。正在写入的 `*.tmp`、上一次有效的 `*.bak` 和战报 `*.png` 均在通配符范围外。[Steam Auto-Cloud 文档](https://partner.steamgames.com/doc/features/cloud)

| 系统 | Root | Path / Add/Replace Path | 典型完整路径 |
| --- | --- | --- | --- |
| Windows | `WinAppDataRoaming` | `Godot/app_userdata/Stock Market Academy/saves` | `%APPDATA%\Godot\app_userdata\Stock Market Academy\saves` |
| macOS | `MacAppSupport` | `Godot/app_userdata/Stock Market Academy/saves` | `~/Library/Application Support/Godot/app_userdata/Stock Market Academy/saves` |
| Linux | `LinuxXdgDataHome` | `godot/app_userdata/Stock Market Academy/saves` | `$XDG_DATA_HOME/godot/app_userdata/Stock Market Academy/saves`（通常为 `~/.local/share/…`） |

macOS 与 Linux 根路径覆盖均选 **Replace Path**，并填入表中的路径。先在 Steam 的开发者测试模式核对每个目标平台生成的 `steam_autocloud.vdf`，实测两个客户端间同步 `career.json`、`career_slot_2.json` 至 `career_slot_4.json`、`daily_records.json`。本机的 `user://settings.json` 在 `saves` 目录之外，设备的显示和音频偏好可独立设置。

## GodotSteam 与成就

1. 选择与 Godot 4.7.2 匹配的 [GodotSteam](https://github.com/GodotSteam/GodotSteam) GDExtension 或对应模块导出模板。用实际 App ID 和正确平台的 Steam API 二进制构建 Steam 专用版本。只在本机调试时使用 `steam_appid.txt`，该文件由 Depot 模板排除。
2. `SmaPlatformBridge` 会在 Steam 单例可用时初始化 Steam、处理回调、读取游戏语言，并同步本地新增和存档中已有的成就。Web、官方无插件导出和 headless 测试沿用本地逻辑。
3. 在后台逐项建立下表的 API Name、两种语言的显示文案、可见性和图标。发布成就配置后，从私有分支实测离线获得后上线同步、重新读档与跨设备同步，核验 Steam 客户端显示及覆盖层。[Steam 成就文档](https://partner.steamgames.com/doc/features/achievements)

| 内部 ID | Steam API Name | 中文标题 | 中文描述 | English title | English description |
| --- | --- | --- | --- | --- | --- |
| observer | ACH_OBSERVER | 市场观察者 | 查看两家不同公司的行情。 | Market Observer | Inspect two different companies. |
| firstPractice | ACH_FIRSTPRACTICE | 动手实践 | 完成任意一个单元的实战任务。 | Hands On | Complete any unit's practice task. |
| academyInitiate | ACH_ACADEMYINITIATE | 学院新生 | 完成第一单元「什么是股票？」。 | Academy Initiate | Complete Unit 1, “What Is a Stock?”. |
| quizAce | ACH_QUIZACE | 满分答卷 | 在任意单元测验中获得 100%。 | Perfect Paper | Score 100% on any unit quiz. |
| bilingual | ACH_BILINGUAL | 双语学习者 | 在学习过程中切换过界面语言。 | Bilingual Learner | Switch the interface language while learning. |
| glossaryExplorer | ACH_GLOSSARYEXPLORER | 术语探索者 | 查看至少三个金融术语。 | Term Explorer | Open at least three glossary terms. |
| stageOneGraduate | ACH_STAGEONEGRADUATE | 第一阶段毕业 | 完成第一阶段的全部四个单元。 | Stage 1 Graduate | Complete all four units of Stage 1. |
| branchGraduate | ACH_BRANCHGRADUATE | 专业分支毕业 | 完成任意一个专业分支单元。 | Branch Graduate | Complete any professional branch unit. |
| allStages | ACH_ALLSTAGES | 全课程毕业 | 完成全部 32 个核心单元。 | Full Curriculum | Complete all 32 core units. |
| firstTrade | ACH_FIRSTTRADE | 第一笔交易 | 完成任意一笔买入或卖出。 | First Trade | Complete any buy or sell. |
| limitMaster | ACH_LIMITMASTER | 限价单掌握者 | 让一笔限价单成功成交。 | Limit Order Master | Get a limit order filled. |
| firstOption | ACH_FIRSTOPTION | 期权首单 | 买入你的第一份期权合约。 | First Option | Buy your first option contract. |
| firstFutures | ACH_FIRSTFUTURES | 期货首单 | 开立第一笔期货仓位。 | First Futures | Open your first futures position. |
| firstShort | ACH_FIRSTSHORT | 首次做空 | 完成第一笔卖空交易。 | First Short | Complete your first short sale. |
| firstMargin | ACH_FIRSTMARGIN | 首次融资 | 使用融资或借券，让保证金开始计息。 | First Leverage | Use margin or borrow shares and accrue financing costs. |
| firstDividend | ACH_FIRSTDIVIDEND | 第一笔股息 | 收到一笔现金股息。 | First Dividend | Receive a cash dividend. |
| firstEtf | ACH_FIRSTETF | 第一只 ETF | 买入或卖出一只模拟 ETF。 | First ETF | Buy or sell a simulated ETF. |
| multiAsset | ACH_MULTIASSET | 多资产入门 | 持有债券、外汇、商品或加密资产中的任意一种。 | Multi-Asset Starter | Hold at least one bond, FX, commodity or crypto position. |
| diversified | ACH_DIVERSIFIED | 分散持仓 | 同时持有 5 个不同标的。 | Diversified | Hold five different instruments at once. |
| cashCushion | ACH_CASHCUSHION | 现金缓冲 | 完成至少 5 笔交易后，仍保留 40% 以上现金。 | Cash Cushion | Keep at least 40% cash after five trades. |
| tenTrades | ACH_TENTRADES | 十笔成交 | 累计完成 10 笔股票成交。 | Ten Fills | Complete ten stock fills. |
| fiftyTrades | ACH_FIFTYTRADES | 五十笔成交 | 累计完成 50 笔股票成交。 | Fifty Fills | Complete fifty stock fills. |
| profitMaker | ACH_PROFITMAKER | 已实现盈利 | 让已实现盈亏转为正数。 | Realized Profit | Turn realized P&L positive. |
| riskAware | ACH_RISKAWARE | 风险意识 | 使用止损或追踪止损订单。 | Risk Aware | Use a stop or trailing-stop order. |
| careerStart | ACH_CAREERSTART | 首次晋升 | 从个人投资者晋升到下一职业等级。 | First Promotion | Get promoted beyond your first career rank. |
| fundFounder | ACH_FUNDFOUNDER | 基金创始人 | 成立自己的模拟基金。 | Fund Founder | Launch your own simulated fund. |
| challengeFirst | ACH_CHALLENGEFIRST | 挑战者 | 完成任意一个挑战。 | Challenger | Complete any challenge. |
| taxLearner | ACH_TAXLEARNER | 税务意识 | 运行一次英国税务实验室估算。 | Tax Aware | Run the UK tax lab estimate once. |
| quantResearcher | ACH_QUANTRESEARCHER | 量化研究员 | 运行一次量化回测或研究。 | Quant Researcher | Run a quant backtest or research task. |
| historian | ACH_HISTORIAN | 历史复盘者 | 完成一次历史实验室交易。 | Market Historian | Complete a trade in the historical lab. |

## 审核问卷与人工交付

- [ ] 核查 `assets/portraits/` 与全部其他面向玩家的美术、声音、剧本和本地化素材，收集来源、授权与 AI 辅助生成记录。按实际情况填写 Pre-Generated AI。程序化行情和音轨使用本地规则合成。[Steam 内容问卷](https://partner.steamgames.com/doc/gettingstarted/contentsurvey)
- [ ] 告知审核员，这是纯单机离线教学模拟。加密资产功能是本地规则和虚拟账本，没有区块链、钱包、代币发行、真实资金、加密货币或 NFT 交易。
- [ ] 商店页填写准确的键鼠与语言支持。用 Windows 真机和 Steam 客户端实测首启、存读档、全屏、语言、退出与 `Shift+Tab` 覆盖层。在 Steam Deck 上实测文字可读性、触屏与 Steam Input 绑定后再声明支持情况。
- [ ] 制作全部商店和库胶囊图、至少 5 张真实游戏截图（16:9，至少 1920×1080）及 30–60 秒预告片，填好商店页再提交。[Steam 图形素材规格](https://partner.steamgames.com/doc/store/assets)
- [ ] 确认是否在首发暂缓 macOS。对 Apple Developer 证书、签名、公证及用户从 Steam 安装后的实际行为完成核验。
- [ ] 确认商店定价与开源策略。当前项目 MIT 文本和既有版权行随桌面包保留，Fusion Pixel Font 与 Godot 使用独立致谢。核对拟发布素材的授权范围后再提交。

## 合成行情与旧存档

四套行情由 `python3 -B tools/generate_synthetic_history.py` 离线生成，使用固定种子、虚构公司、模拟交易日、市场与行业因子。基准代码为 `SMA-MKT`，避免与上市证券代码重合。原有 100 个职业股票代码保持不变。

旧版职业、挑战和每日记录仍可读取。旧历史实验室账户保存在职业 JSON 的 `history.legacyRuns` 中。打开新版场景时使用新的虚拟账户，避免将旧持仓成本及历史价格带入新数据版本。
