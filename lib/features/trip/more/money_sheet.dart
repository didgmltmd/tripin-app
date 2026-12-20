// 경비 정산(여행 메뉴 '경비 정산'): 한 장(fraction 0.9)에 예산 · 정산 · 지출을 차례로.
// - 머리 카드: '지금까지 쓴 돈' 합계(원) + '1인 {원}' · 예산을 알면 '1인 예상 {원}'과 막대(쓴 돈 / 예상), [예상 근거] 펼침(항목·근거).
// - 정산: 보낼 돈 줄('민준 → 지우' + 금액 + [보냈어요]) · 없으면 '정산할 돈이 없어요'.
// - 지출 n: 줄(분류 아이콘 · 메모 또는 분류 · '지우 냄 · 1월 15일' · 오른쪽 원래 통화 금액 + 원). 고칠 수 있는 줄을 누르면 지우기 확인.
// - 바닥 [지출 넣기] → showAddExpense: 금액 + 통화(여행지 통화 → 원) + 분류 칩 + 낸 사람 칩(기본 나) + 메모. 지금 멤버 모두 똑같이 나눈다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/sheets/app_sheet.dart';
import '../../../ui/sheets/confirm_sheet.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/chips.dart';
import '../../../ui/widgets/cta_bar.dart';
import '../../../ui/widgets/disclosure.dart';
import '../../../ui/widgets/field.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../ui/widgets/status_view.dart';
import '../../../ui/widgets/toast.dart';
import 'more_logic.dart';

const kMoneyTitle = '경비 정산';

Future<void> showMoneySheet(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.9),
      semanticsLabel: kMoneyTitle,
      builder: (context) => AppSheetBody(
        title: kMoneyTitle,
        scrollBody: false,
        body: (context) => _MoneyBody(tripId: tripId),
        footer: CtaBar(
          topLine: false,
          children: [TButton('지출 넣기', icon: TI.plus, full: true, onPressed: () => showAddExpense(context, tripId))],
        ),
      ),
    );

String _categoryIcon(String c) => switch (c) {
      'food' => TI.catRestaurant,
      'transport' => TI.transit,
      'stay' => TI.catStay,
      'shopping' => TI.catShopping,
      'sight' => TI.catSight,
      _ => TI.wallet,
    };

class _MoneyBody extends ConsumerStatefulWidget {
  const _MoneyBody({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_MoneyBody> createState() => _MoneyBodyState();
}

class _MoneyBodyState extends ConsumerState<_MoneyBody> {
  final Set<String> _paying = {};

  Future<void> _paid(Transfer t) async {
    final k = '${t.fromUserId}-${t.toUserId}';
    if (_paying.contains(k)) return;
    setState(() => _paying.add(k));
    await runAction(context, () => ref.read(actionsProvider).markPaid(widget.tripId, t), success: '보냈다고 적었어요');
    if (mounted) setState(() => _paying.remove(k));
  }

  Future<void> _delete(Expense e) => showConfirmSheet(
        context,
        title: '이 지출을 지울까요?',
        sub: '${expenseTitle(e)} · ${money(e.amount, e.currency)}',
        confirm: '지우기',
        danger: true,
        onConfirm: () async {
          await ref.read(actionsProvider).deleteExpense(widget.tripId, e.id);
          toast('지출을 지웠어요', tone: ToastTone.success);
        },
      );

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final ex = ref.watch(expensesProvider(widget.tripId));
    final st = ref.watch(settlementProvider(widget.tripId));
    final bu = ref.watch(budgetProvider(widget.tripId));
    if (!ex.hasValue) {
      if (ex.hasError) return ErrorView(ex.error!, retry: () => ref.invalidate(expensesProvider(widget.tripId)));
      return const SkeletonScope(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: T.gutter),
          child: Column(children: [SkBox(h: 120, r: T.rLg), SizedBox(height: T.s4), SkBox(h: 56), SizedBox(height: T.s2), SkBox(h: 56)]),
        ),
      );
    }
    final list = ex.requireValue;
    final budget = bu.valueOrNull;
    final settle = st.valueOrNull;
    final perPerson = budget?.spentPerPersonKrw;
    final est = budget?.totalKrw;
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: T.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 머리 카드
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Container(
              padding: const EdgeInsets.all(T.s4),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rLg)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('지금까지 쓴 돈', style: t.caption.copyWith(color: c.text2)),
                  Text(won(list.totalKrw), style: TripinText.tabular(t.title1.copyWith(color: c.text1))),
                  if (perPerson != null) Text('1인 ${won(perPerson)}', style: TripinText.tabular(t.body2.copyWith(color: c.text2))),
                  if (est != null && est > 0) ...[
                    const SizedBox(height: T.s3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        height: 6,
                        child: Stack(
                          children: [
                            Positioned.fill(child: ColoredBox(color: c.line)),
                            FractionallySizedBox(
                              widthFactor: ((perPerson ?? 0) / est).clamp(0.0, 1.0),
                              child: ColoredBox(color: (perPerson ?? 0) > est ? c.danger : c.accent),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: T.s1),
                    Text('1인 예상 ${won(est)}${budget?.days == null ? '' : ' · ${budget!.days}일'}', style: TripinText.tabular(t.caption.copyWith(color: c.text2))),
                  ],
                ],
              ),
            ),
          ),
          if (budget != null && budget.items.isNotEmpty)
            Disclosure(
              '예상 근거',
              child: Column(
                children: [
                  for (final i in budget.items)
                    ListRow(
                      title: i.label,
                      meta: i.basis,
                      minHeight: 52,
                      trailing: Text(i.amountKrw == null ? '모름' : won(i.amountKrw!), style: TripinText.tabular(t.body2.copyWith(color: i.inTotal ? c.text1 : c.text2))),
                    ),
                ],
              ),
            ),
          // 정산
          const SectionHeader('정산'),
          if (settle == null)
            const SizedBox(height: 56)
          else if (settle.transfers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: SizedBox(height: 44, child: Align(alignment: Alignment.centerLeft, child: Text('정산할 돈이 없어요', style: t.body2.copyWith(color: c.text2)))),
            )
          else
            for (final tr in settle.transfers)
              ListRow(
                key: ValueKey('transfer-${tr.fromUserId}-${tr.toUserId}'),
                title: transferLine(tr),
                meta: won(tr.amount),
                minHeight: 60,
                trailing: TButton(
                  '보냈어요',
                  size: TButtonSize.s,
                  tone: TButtonTone.secondary,
                  loading: _paying.contains('${tr.fromUserId}-${tr.toUserId}'),
                  semanticsLabel: '${transferLine(tr)} ${won(tr.amount)} 보냈어요',
                  onPressed: () => _paid(tr),
                ),
              ),
          // 지출
          SectionHeader('지출', note: list.expenses.isEmpty ? null : '${list.expenses.length}건'),
          if (list.expenses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: Text('아래 [지출 넣기]로 쓴 돈을 적으면 누가 누구에게 얼마를 보낼지 계산해요.', style: t.body2.copyWith(color: c.text2)),
            ),
          for (final e in list.expenses)
            ListRow(
              key: ValueKey('expense-${e.id}'),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: TripinIcon(_categoryIcon(e.category), size: 20, color: c.text2),
              ),
              title: expenseTitle(e),
              meta: expenseMeta(e),
              semanticsLabel: '${expenseTitle(e)}, ${money(e.amount, e.currency)}, ${expenseMeta(e)}${e.canEdit ? ', 눌러서 지우기' : ''}',
              trailing: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(money(e.amount, e.currency), style: TripinText.tabular(t.body2Strong.copyWith(color: c.text1))),
                  if (e.currency != 'KRW') Text(won(e.amountKrw), style: TripinText.tabular(t.micro.copyWith(color: c.text2))),
                ],
              ),
              onTap: e.canEdit ? () => _delete(e) : null,
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 지출 넣기
// ---------------------------------------------------------------------------

Future<void> showAddExpense(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.content(),
      semanticsLabel: '지출 넣기',
      builder: (context) => _AddExpense(tripId: tripId),
    );

class _AddExpense extends ConsumerStatefulWidget {
  const _AddExpense({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_AddExpense> createState() => _AddExpenseState();
}

class _AddExpenseState extends ConsumerState<_AddExpense> {
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _memo = TextEditingController();
  final ValueNotifier<bool> _saving = ValueNotifier(false);
  late final List<String> _currencies;
  late String _currency;
  String _category = 'food';
  int? _payer;

  @override
  void initState() {
    super.initState();
    final trip = ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(widget.tripId))?.trip ?? Trip(id: widget.tripId);
    _currencies = expenseCurrencies(trip);
    _currency = _currencies.first;
    _payer = ref.read(sessionProvider).user?.id;
    void l() {
      if (mounted) setState(() {});
    }

    _amount.addListener(l);
    _saving.addListener(l);
  }

  @override
  void dispose() {
    _amount.dispose();
    _memo.dispose();
    _saving.dispose();
    super.dispose();
  }

  num? get _value => parseAmount(_amount.text, _currency);

  Future<void> _save() async {
    final v = _value;
    if (v == null || _saving.value) return;
    final memo = _memo.text.trim();
    final input = ExpenseInput(amount: v, currency: _currency, payerId: _payer, category: _category, memo: memo.isEmpty ? null : memo);
    final ok = await runAction(context, () => ref.read(actionsProvider).addExpense(widget.tripId, input), success: '${money(v, _currency)}을 적었어요', busy: _saving);
    if (ok && mounted) SheetScope.close<void>(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final members = (ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?)?.members ?? const <Member>[];
    final busy = _saving.value;
    final bad = _amount.text.trim().isNotEmpty && _value == null;
    Widget label(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(T.gutter, T.s2, T.gutter, 0),
          child: Text(s, style: t.captionStrong.copyWith(color: c.text1)),
        );
    return PopScope(
      canPop: !busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: '지출 넣기'),
          Flexible(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.only(bottom: T.s3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                    child: TField(
                      label: '금액',
                      placeholder: _currency == 'KRW' ? '예: 12000' : (kZeroDecimal.contains(_currency) ? '예: 1200' : '예: 12.50'),
                      controller: _amount,
                      max: 12,
                      autofocus: true,
                      locked: busy,
                      keyboardType: TextInputType.numberWithOptions(decimal: !kZeroDecimal.contains(_currency)),
                      error: bad ? (kZeroDecimal.contains(_currency) ? '숫자만 넣어 주세요' : '소수 둘째 자리까지 넣어 주세요') : null,
                      help: _value == null ? null : money(_value!, _currency),
                    ),
                  ),
                  if (_currencies.length > 1)
                    ChipRow([
                      for (final cur in _currencies)
                        TChip(cur == 'KRW' ? '원' : cur, selected: _currency == cur, onTap: busy ? null : () => setState(() => _currency = cur)),
                    ]),
                  label('분류'),
                  ChipRow([
                    for (final cat in kExpenseCategories)
                      TChip(expenseCategoryLabel(cat), selected: _category == cat, onTap: busy ? null : () => setState(() => _category = cat)),
                  ]),
                  if (members.length > 1) ...[
                    label('낸 사람'),
                    ChipRow([
                      for (final m in members) TChip(m.nickname, selected: _payer == m.id, onTap: busy ? null : () => setState(() => _payer = m.id)),
                    ]),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(T.gutter, T.s2, T.gutter, 0),
                    child: TField(label: '메모(선택)', placeholder: '예: 이치란 라멘', controller: _memo, max: 60, locked: busy, submitKeepsKeyboard: true, onSubmitted: (_) => _save()),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                    child: Text(members.length > 1 ? '함께 가는 ${members.length}명이 똑같이 나눠요.' : '혼자면 정산 없이 쓴 돈만 모아요.', style: t.caption.copyWith(color: c.text2)),
                  ),
                ],
              ),
            ),
          ),
          CtaBar(topLine: false, children: [TButton('넣기', full: true, loading: busy, onPressed: _value == null ? null : _save)]),
        ],
      ),
    );
  }
}
