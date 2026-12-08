// F1 4단계 이름·확인(명세 §7 F1, 웹 steps.tsx StepName): 이름 입력(미리 채움 '{도시} {월}월 여행', 최대 40)
// + (addSaveId면) ReelThumb m + '{장소}{을/를} 바로 담아요' + Disclosure '취향 남기기(선택)'(관심사 칩 8 · 1인 하루 식비 칩 4 · 안내).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../data/models/models.dart';
import '../../../ui/reel/reel_thumb.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/chips.dart';
import '../../../ui/widgets/disclosure.dart';
import '../../../ui/widgets/field.dart';
import '../../../util/format.dart';
import '../draft.dart';

class NameStep extends StatelessWidget {
  const NameStep({
    super.key,
    required this.draft,
    required this.titleCtl,
    required this.onTitle,
    required this.onSubmit,
    required this.onTaste,
    required this.onBudget,
    this.addSave,
  });

  final Draft draft;
  final TextEditingController titleCtl;
  final ValueChanged<String> onTitle;
  final VoidCallback onSubmit;
  final void Function(String taste, bool on) onTaste;
  final ValueChanged<String> onBudget;
  final Save? addSave;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final save = addSave;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TField(
          label: '여행 이름',
          max: 40,
          controller: titleCtl,
          action: TextInputAction.done,
          onChanged: onTitle,
          onSubmitted: (_) => onSubmit(),
        ),
        if (save != null) ...[
          const SizedBox(height: T.s4),
          AddLine(save: save),
        ],
        const SizedBox(height: T.s3),
        Disclosure(
          '취향 남기기(선택)',
          child: Padding(
            padding: const EdgeInsets.only(bottom: T.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('관심사(여러 개)', style: t.captionStrong.copyWith(color: c.text2)),
                const SizedBox(height: T.s1),
                Wrap(
                  spacing: T.s2,
                  children: [
                    for (final x in kTastes) TChip(x, selected: draft.tastes.contains(x), onTap: () => onTaste(x, !draft.tastes.contains(x))),
                  ],
                ),
                const SizedBox(height: T.s3),
                Text('1인 하루 식비', style: t.captionStrong.copyWith(color: c.text2)),
                const SizedBox(height: T.s1),
                Wrap(
                  spacing: T.s2,
                  children: [
                    for (final b in kBudgets) TChip(b, selected: draft.budget == b, onTap: () => onBudget(draft.budget == b ? '' : b)),
                  ],
                ),
                const SizedBox(height: T.s2),
                Text('함께하는 친구들이 여행 정보에서 볼 수 있어요.', style: t.caption.copyWith(color: c.text2)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// '{장소}{을/를} 바로 담아요' 줄: 썸네일 + caption 한 줄(장소 이름은 사용자 원문, 넘치면 이름만 말줄임 — 웹 AddLine)
class AddLine extends StatelessWidget {
  const AddLine({super.key, required this.save});
  final Save save;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final particle = josa(save.title, JosaPair.eulReul).substring(save.title.length);
    return Row(
      children: [
        ReelThumb(save: save, size: ThumbSize.m),
        const SizedBox(width: T.s3),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(save.title, style: t.body2Strong.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Text('$particle 바로 담아요', style: t.body2.copyWith(color: c.text2), maxLines: 1),
            ],
          ),
        ),
      ],
    );
  }
}
