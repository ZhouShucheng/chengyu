import '../../ui/ui.dart';

/// 新建主题弹窗「问 AI」复制的提示词。
///
/// 触发器、模板与参数白名单直接从 [motionGlobalTriggerEntries] /
/// [MotionEffectKind] / [motionEffectParams] 读取，词表调整后提示词自动同步。
String buildThemeAiPrompt() {
  final triggerLines = StringBuffer();
  for (final entry in motionGlobalTriggerEntries) {
    final catalog = [
      for (final id in motionWhitelistForGlobalEntry(entry))
        if (motionCatalogProgram(id) != null)
          '${motionCatalogProgram(id)!.name} $id',
    ].join(' / ');
    triggerLines.writeln(
      '- ${entry.key}（${entry.label}，驱动 ${entry.trigger.driver.label}）：$catalog',
    );
  }
  final paramLines = <String>[];
  for (final effect in MotionEffectKind.values) {
    final keys = motionEffectParams[effect];
    if (keys == null || keys.isEmpty) continue;
    paramLines.add('${effect.key} {${keys.join(', ')}}');
  }
  final templateLines = [
    for (final effect in MotionEffectKind.values) effect.key,
  ].join(' / ');
  final springNames = motionSprings.keys.join(' / ');
  final visualNames = [
    for (final visual in MotionVisualKind.values)
      '${visual.label} ${visual.key}',
  ].join(' / ');

  return '''你是「成屿」App 的主题设计师。请根据我描述的主题风格，生成一份可直接粘贴到 App「新建主题」弹窗的完整主题 JSON。

【工作方式】
1. 如果我只发送了这段提示词，先用一句话问我想要什么风格、明暗和动画偏好；如果我已经在对话里说明了需求（包括“其余按你推荐”），直接完成设计，不要反复追问。
2. 回复结构：先用 2–4 行简短说明搭配思路（字体、材质、圆角、动画为什么这样搭配），然后只输出一个 ```json 代码块，代码块内放完整 JSON；不要输出其他代码块、注释或多余解释。
3. 我要求修改时，每次重新输出简短说明和一份完整的新 ```json 代码块。

【输出格式与必填字段】
- 只生成 JSON，不要生成 Dart 代码或主题包文件；JSON 必须是合法对象，不要注释、不要尾逗号。
- 顶层必须显式写出：version（固定 1）、format（固定 "chengyu-theme"）、id、"name"、mode（只能是 "日间" 或 "夜间"）、family、fontScale、flat、radius、border、shadow、cell、colors。
- id 使用小写英文、数字和连字符；不要使用 light、dark、pixel-dark、pixel-light、svg-test。
- 不要写 extends、font、background、preview、iconFiles；这是不依赖外部资源的纯 JSON 主题。
- 严禁省略 family、flat 和 fontScale：App 未写 family 时默认像素字体 FusionPixel，未写 flat 时默认 false 会保留棋盘格和硬投影。

【风格决策表：先判断风格，再选参数，禁止混搭】
A. 玻璃拟态 / 毛玻璃 / 玻璃材质：
- 必须 family: "sans-serif"，fontScale: 1.15，flat: true，radius 16–22，border: 1，shadow: 0。
- 颜色要体现薄玻璃：page 选柔和的冷白/雾蓝或深蓝灰；panel、field、sunk、frame 使用 #AARRGGBB 半透明色（alpha 约 66–E6，按明暗调整），panelDot 与 panel 同色；不要纯白不透明的卡片堆叠。
- 动画要顺滑轻柔：页面进入 / 退出用 slideFade 或 fade + soft，浮层打开用 scaleFade + soft，进度变化用 fill，press 用 press 或 sink + soft，item.remove 用 dissolve + soft；禁止 steps、FusionPixel、runner、squish、tilt、split。
- 如果指定下雨：ambient 绑定到 starfield/rain/bubbles 程序，并给出冷色雨滴的 backgroundMotion。
- 纯 JSON 不能携带背景图，也不能真正做高斯模糊；玻璃感只能用半透明色、圆角、细描边和扁平模式模拟，不要声称有背景图。
B. 现代 / 极简 / 扁平 / 清新 / 柔和 / 商务 / 科技：
- family: "sans-serif"，fontScale: 1.15，flat: true，radius 12–18，border: 1，shadow: 0；颜色要有干净层次；progress.change 用 fill，按压用 press 或 sink，禁止像素字体与 steps。
C. 像素 / 复古 / 8-bit / 街机 / 点阵：
- family: "FusionPixel"，fontScale: 1，flat: false，cell: 8，border: 2，shadow: 4，radius: 0（或很小圆角）；可用 steps 6–12、progress.change 用 runner 或 blocks、press 用 squish 或 sink、reorder.lift 用 tilt、item.remove 用 split 或 shatter、页面用 strong 位移。
- 只有明确出现像素/街机/复古/8-bit 等词时才使用 FusionPixel 和 steps。
D. 其他风格（赛博、自然、暗黑、二次元等）：
- 用户没有明确说像素/复古/街机时，一律按现代风格处理：sans-serif + flat: true；再根据关键词选择配色、圆角和流畅动效。

【颜色 colors】
必须给全这 18 个基础色，值用 "#RRGGBB" 或 "#AARRGGBB"：
- page / pageDot：页面底色 / 页面棋盘格点
- panel / panelDot：卡片底色 / 卡片棋盘格点
- sunk / sunkDot：凹陷区域底色 / 棋盘格点
- field / fieldDot：输入框底色 / 棋盘格点
- frame：描边；shade：硬阴影与分隔线；focus：焦点框
- accent：主强调色；accentDark：强调色暗部；success：成功色；danger：危险色
- text：主文字；muted：次要说明文字；label：标签文字
可选颜色：icon（省略时由 label 派生）、disabled、overlay、selection、scrollbar、divider。
保证可读性：text 对 page 对比度尽量 ≥ 4.5:1，muted/label 对 page ≥ 3:1；accent 与自动推导的黑/白前景清晰可读。

【外观参数】
- radius 是全局圆角；border 是描边宽度；shadow 是硬阴影偏移；cell 是棋盘格边长；flat 为 true 时关闭棋盘格、硬投影和角落括角。
- 可选面板圆角对象 radii：panel、button、field、dialog、thumb、chip、segment、badge、tabCover。
- 可选 metrics：bracket、xs、sm、md、lg、xl、buttonHeight、fieldHeight、iconSmall、icon、iconGap、progressHeight、coverThumb、historyThumb、tabBarHeight、tabBarCoverSize、tabBarCoverGap、quickButton、selectAllButton、popoverWidth、popoverMaxHeight、colorLabelWidth、actionButtonHeight、disabledOpacity，以及 pagePadding、panelPadding、wellPadding；内边距写数字或 [左, 上, 右, 下] 四元数组。
- 可选 dense（布尔，紧凑字号）；fontScale（建议 0.9–1.15，sans-serif 推荐 1.15，FusionPixel 推荐 1）。
- 可选 icons：默认图标名 → 内置 Material 图标名，例如 {"check":"done","edit_outlined":"edit"}；不确定就省略。
- 可选 author / license / source。

【动画 motion】
- 可选 motion：fast、base、slow、toast 为毫秒，建议 fast 90–160、base 180–280、slow 300–420、toast 2500–3500；standard、emphasized 可选曲线名：linear、ease、easeIn、easeOut、easeInOut、easeInCubic、easeOutCubic、easeInOutCubic、easeOutBack、easeOutQuint、fastOutSlowIn。
- 可选 motionProfile：{ "programs": [...], "bindings": [...] }，用于覆盖全局触发器或特殊位置的动画。
  - 简单做法：binding 的 program 直接填写下面「内置动画目录」里的成品 id（例如 builtin.tap.snow），不需要在 programs 里定义。App 内用户只能从该目录按事件白名单选择。
  - 高级做法：在 programs 里定义自定义程序（可组合多层），binding 引用 theme.xxx。
  - program：{"id":"theme.xxx","name":"名称","tier":"soft|default|strong","spring":"standardFastSpatial","strength":1,"layers":[{"effect":"模板名","params":{...},"start":0,"end":1}]}
  - program 的 spring 可选值：$springNames；写了 spring 时运行时优先用弹簧，仍可保留 duration / curve 作为回退。
  - program 可选 visual（仅空状态视觉成品使用，内置视觉 id：$visualNames），只接受受控 id，不接受文件路径；一般可直接绑定目录成品 builtin.empty.musicRecord。
  - binding：{"trigger":"触发器 key","scope":"global","match":{"surface":"dialog"},"program":"theme.xxx","mode":"replace"}；scope 可用 global / role:button / anchor:recommendSource / instance:homeCard.parse / anchor:parsingCard；mode 可用 replace 或 add。
- 可用效果模板：$templateLines。
- 内置动画目录 / 可用触发器（每行冒号后为该事件白名单内的成品「名称 id」，binding 可直接引用）：
$triggerLines- 只有装饰 / 点击 / 背景等允许使用 none 模板表达“无动效”。
- params 白名单（不确定就省略，避免越界）：${paramLines.join('；')}。
- 动效要与风格统一，不要所有触发器都写 strong；玻璃/现代主题所有程序都不写 steps。

【背景动效 backgroundMotion】
- 只有 ambient 绑定到 starfield、rain 或 bubbles 程序时才需要配置；程序可在 motionProfile.programs 中定义，例如 {"id":"theme.ambient","name":"雨滴","layers":[{"effect":"rain"}]}，并用 binding {"trigger":"ambient","scope":"global","program":"theme.ambient"} 绑定。
- 可用字段：{"stars": 120, "twinkle": 0.6, "speed": 1, "drift": 0.06, "minSize": 0.8, "maxSize": 2.4, "colors": ["#FFFFFF"], "glow": 0.35}
- stars 1–400，twinkle 与 glow 0–1，speed 0.1–4，drift 0–0.5，colors 为颜色数组。

【输出前自检】
1. 我没有明确说像素/复古/街机/8-bit：family 必须是 "sans-serif"，flat 必须是 true，且不能出现 FusionPixel、runner、squish、tilt、split、steps、棋盘格背景。
2. 如果说了玻璃/毛玻璃：必须 sans-serif + flat true + radius ≥ 16 + shadow 0，panel/field/sunk/frame 有半透明 #AARRGGBB，progress.change 必须是 fill。
3. 若选择了 rain/starfield/bubbles：ambient 绑定、程序与 backgroundMotion 必须成套出现。
4. JSON 能解析，18 个基础颜色齐全，mode 只有日间/夜间，所有触发器和模板都在上面的清单内。
5. 回复里只出现一个 ```json 代码块，代码块内不要 Markdown、注释或尾逗号。

现在请开始：先确认或询问我的主题需求，然后按上面的工作方式输出。''';
}
