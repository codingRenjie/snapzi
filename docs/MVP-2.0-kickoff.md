# MVP 2.0 复习 — 新会话入口

**基线提交：** `0ebccab`（MVP 1.0 已交付）  
**本迭代目标：** 仅做 **复习**；不重构学新字三段主链。  
**权威边界：** [MVP-scope.md](./MVP-scope.md) §5、[SnapZi-PRD.md](./SnapZi-PRD.md) §4.2 / §4.6、[page-structure.md](./page-structure.md) 页面 28+。

---

## 1. 文档包（请先读）

| 文档 | 用途 |
|------|------|
| [MVP-scope.md](./MVP-scope.md) | 1.0/2.0 切分、§5 Must/Should/验收 |
| [SnapZi-PRD.md](./SnapZi-PRD.md) | 掌握度、日课弧线、Leitner 简化 |
| [page-structure.md](./page-structure.md) | 01–27 交互；**28+ 待 2.0 补全** |
| [keywords-p0.json](./keywords-p0.json) + [character-library.md](./character-library.md) | P0 39 字与关联词 |
| [product-concept.md](./product-concept.md) | 可选：复习「隐形引擎」、亲子节奏 |

上架/TestFlight 时再读 [privacy-policy.md](./privacy-policy.md)。视觉对齐可用 `docs/页面示意图/`。

> **已删除文档：** `keyword-families.md` 仅作历史引用；字表以 `keywords-p0.json` / `character-library.md` 为准。

---

## 2. 1.0 代码锚点（改 2.0 时勿破坏）

| 区域 | 路径 |
|------|------|
| 路由 | `snapzi/snapzi/Navigation/SnapZiRoute.swift`, `RootNavigationView.swift` |
| 进度模型 | `Models/LearnedCharacter.swift`, `MasteryLevel.swift`, `CharacterProgressStore`（及 SwiftData 用法） |
| 题目与重练 | `Services/PracticeQuestionBuilder.swift`（含 `PracticeReplay`） |
| 三段练习 UI | `Views/P08/Segment1PracticeFlow.swift`, `P11/Segment2PracticeFlow.swift`, `P20/Segment3PracticeFlow.swift` |
| 段完成庆祝 | `Views/P09/SegmentCelebrationView.swift` |
| Hub / 选字 | `Views/P03/CharacterHubView.swift`, `P02/KeywordSelectionView.swift` |
| 复习入口（当前置灰） | `Views/P01/HomePageView.swift`, `P26/CollectionLibraryViews.swift` |
| 语音 / 识别 / 音效 | `SpeechService.swift`, `SpeechRecognitionService.swift`, `FeedbackSound.swift`, `AudioSessionActivation.swift` |
| 书写笔顺 | `HanziStrokeGuide.swift`, `Resources/hanzi-strokes-p0.json` |

**约束：** 不要重新引入会阻塞段 2/3 TTS 的「练习页 speech 全局门闩」；全橙重练依赖 `PracticeReplay`（`viewInstanceID`, `hubPathDepth`, `popToPracticeHub`, `speechEpoch`）。改语音或导航后需测 **Hub 全橙 → 重练三段**。

---

## 3. 文档 vs 实现（以代码为准）

| 主题 | page-structure 描述 | 当前实现 |
|------|---------------------|----------|
| 一段对/错 | 每题跳转页面 09 / 10 | **同页**反馈（08）；**整段全对**后 `segmentCelebration` |
| 一段收声 | 背景音后自动开麦 | 孩子点 **麦克风**（真机/TTS 策略） |
| 掌握度 | PRD 五态 | 1.0 用 **三环** + `fullyMastered`；五态与复习池在 2.0 对齐 |

---

## 4. 2.0 已预留、待接线

`LearnedCharacter` 已有字段：`nextReviewAt`, `reviewIntervalDays`, `masteryRaw`（`MasteryLevel`）。  
**尚未实现：** 到期调度、复习会话 UI、答错回退、写回间隔。入口仍为 `disabled: true`（01 / 26 / 27）。

---

## 5. 2.0 设计空白（本迭代要补）

- 页面 **28+** 子流程与题型列表（复用/精简段 1–2 题型，见 MVP-scope §5.1）
- 「部分环完成是否进复习池」细则
- 路由枚举与 `SnapZiRoute` 扩展

验收见 [MVP-scope.md](./MVP-scope.md) §5.4。
