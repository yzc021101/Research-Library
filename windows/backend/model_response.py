"""Render the evidence returned by financial model lookup in both native clients."""
STATUS_TEXT = {
    'workbook_unreadable': '当前无法读取所选模型，请检查原文件或使用普通检索。',
    'lookup_timeout': '这份模型超过本次读取时限，请使用普通检索。',
    'unit_conflict': '原表的单位标注冲突，请对照以下位置。',
    'definition_review': '原表仅能确认以下特定统计口径，请核对后使用。',
    'scenario_only': '仅在情景测算表中找到候选值，请在原表核实公司基准口径。',
    'ambiguous': '找到多个候选值，请核对年度、情景和指标口径。',
    'unit_unconfirmed': '已定位单元格，请核对原表单位。',
    'review_zero': '原表保存值为零，请核对该年度是否有预测。',
    'no_confirmed_match': '未找到可核实的年度指标。',
    'no_matching_workbook': '没有找到相符的工作簿，可改用原文件名或公司代码。',
    'source_changed_or_missing': '原文件已变更或移除，请先同步资料。',
    'select_model': '找到多份工作簿，请选择一个版本。',
}
SCALES = {1000:'千', 1000000:'百万', 100000000:'亿', 1000000000:'十亿'}
CURRENCIES = {'CNY':'元人民币', 'USD':'美元', 'TWD':'新台币', 'KRW':'韩元', 'EUR':'欧元', 'HKD':'港元'}

def describe(result):
    lines = [STATUS_TEXT[result['status']]] if result['status'] in STATUS_TEXT else []
    if result.get('document'):
        lines.append(result['document']['file_name'])
    for item in [result.get('evidence'), *result.get('alternatives',[])]:
        if not item:
            continue
        period = {'FY':'财年', 'CY':'自然年'}.get(item.get('period_basis'))
        context = ' · '.join(str(x) for x in (item['year_label'], period, item.get('reporting_basis'), item.get('scenario'), item['label']) if x)
        currency = item.get('currency')
        unit = SCALES.get(item.get('scale'), '') + CURRENCIES.get(currency,currency or '（币种待核）')
        if not item.get('scale'):
            unit = '单位待核'
        value = f"{item['value']:,.6f}".rstrip('0').rstrip('.')
        lines.append(f"{context} · {value} {unit}  ({item['sheet']}!{item['cell']})")
    return '\n'.join(lines)
