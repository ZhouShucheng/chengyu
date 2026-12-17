import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 预设编辑产生未保存草稿时，取消 / 退出页面前的保存确认结果。
enum PresetSaveChoice { stay, discard, save }

/// 新建或修改预设后取消 / 退出页面时的统一确认框。
Future<PresetSaveChoice> showPresetSavePrompt(
  BuildContext context, {
  required bool isNew,
}) async {
  final choice = await showPixelDialog<PresetSaveChoice>(
    context: context,
    title: '保存预设？',
    subtitle: isNew ? '新建的预设尚未保存。' : '修改尚未保存。',
    actions: const [
      PixelDialogAction<PresetSaveChoice>(label: '继续编辑'),
      PixelDialogAction<PresetSaveChoice>(
        label: '不保存',
        value: PresetSaveChoice.discard,
        danger: true,
      ),
      PixelDialogAction<PresetSaveChoice>(
        label: '保存',
        value: PresetSaveChoice.save,
        primary: true,
      ),
    ],
  );
  return choice ?? PresetSaveChoice.stay;
}
