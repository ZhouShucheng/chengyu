/// 用户可单独覆盖的颜色角色。
///
/// 这些角色不新增文字级别：L1–L5 是结构级别，`micro` 是 L5 紧凑变体，
/// `icon` 是默认 / 次级图标的着色角色。选中的强调色、危险色、禁用色等
/// 语义状态不属于这里。
enum TextColorRole { display, heading, label, body, caption, icon, micro }
