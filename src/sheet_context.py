"""Resolve sheet-wide evidence using independent annual income statement totals."""
import math
import re

def known_section(label, queries, aliases, normalize):
    text=normalize(label)
    for query in queries:
        names={normalize(item) for item in [query.removesuffix('收入'),*aliases.get(query,[])]}
        if text in names:
            return query
    return None

def apply_statement_units(candidates):
    # Two separately labelled amounts must agree in the same annual column pair.
    # This deliberately does not match a single reference value across currencies.
    totals={}
    for metric in ('公司总收入','毛利润'):
        for hit in candidates.get(metric,[]):
            if hit['corroboration_only'] or not hit['value']:continue
            key=hit['sheet'],re.match(r'[A-Z]+',hit['cell'])[0]
            bucket=totals.setdefault(key,{})
            bucket.setdefault(metric,[]).append(hit)
    for key,items in totals.items():
        if len(items)!=2:continue
        units={}
        for refkey,refs in totals.items():
            if refkey[0]==key[0] or len(refs)!=2:continue
            for name,local in items.items():
                options={(h['currency'],h['scale']):h for h in refs[name] if h['currency'] and h['scale'] and
                         any(math.isclose(h['value'],b['value'],rel_tol=1e-10) for b in local)}
                if name=='公司总收入':matches=options
                else:
                    for u in options.keys() & matches.keys():
                        a,b=matches[u],options[u]
                        if not math.isclose(a['value'],b['value']):units[u]=[refkey[0]+'!'+a['cell'],refkey[0]+'!'+b['cell'],refkey[0]+'!'+a['unit_cell']]
        if len(units)!=1:continue
        (currency,scale),proof=next(iter(units.items()))
        for hits in candidates.values():
            for h in hits:
                if h['sheet']!=key[0] or re.match(r'[A-Z]+',h['cell'])[0]!=key[1]:continue
                if h['currency'] or (h['scale'] and h['scale']!=scale):continue
                if h['unit_text'] and not h['scale']:continue
                h.update(currency=currency,scale=scale,unit_text='按同年度收入、毛利润核对',unit_cell=proof[-1],unit_anchors=proof)

def quarter_sum(expr,row):
    """Accept only four consecutive saved cells from the same row, with no multipliers."""
    from openpyxl.utils import column_index_from_string
    if not isinstance(expr,str) or not expr.startswith('='):return set()
    formula=expr.upper().replace('$','').replace(' ','').removeprefix('=').removeprefix('+')
    token=r'([A-Z]+)([1-9][0-9]*)'
    colon=re.fullmatch('SUM\\('+token+':'+token+'\\)',formula)
    if colon and int(colon[2])==row and int(colon[4])==row:
        a,b=map(column_index_from_string,(colon[1],colon[3]))
        return set(range(a,b+1)) if b-a==3 else set()
    if formula.startswith('SUM(') and formula.endswith(')'):formula=formula[4:-1].replace(',','+')
    parts=[re.fullmatch(token,item) for item in formula.split('+')]
    if len(parts)!=4 or not all(m and int(m[2])==row for m in parts):return set()
    cols={column_index_from_string(m[1]) for m in parts}
    return cols if len(cols)==4 and max(cols)-min(cols)==3 else set()

def revenue_mix_columns(caption, header, year):
    """A mix table may hold percentages. Collect only explicitly dated quarter headers."""
    if not re.fullmatch(r'(?:sales|revenue) mix by [\w ]+', caption.strip(), re.I):
        return {}
    columns = {}
    for cell in header:
        match = re.fullmatch(r'([1-4])Q(\d{2}|20\d{2})[AEF]?', str(cell.value or ''), re.I)
        if match and int(match[2]) in (year % 100, year):
            columns[cell.column] = int(match[1])
    return columns


def additive_amount(formula, cell, row, quarters):
    refs = quarter_sum(formula, cell.row)
    if sorted(quarters.get(col, 0) for col in refs) != [1, 2, 3, 4]:
        return False
    parts = [row[col-1] for col in sorted(refs)]
    if any(type(c.value) not in (int,float) or '%' in c.number_format for c in parts):
        return False
    return math.isclose(cell.value, sum(c.value for c in parts), rel_tol=1e-9, abs_tol=1e-8)


def note_quarters(formula_sheet,hits):
    from openpyxl.utils.cell import coordinate_to_tuple
    by_row={}
    for group in hits.values():
        for h in group:
            if h['period_basis'] in ('FY','CY'):
                r,c=coordinate_to_tuple(h['cell'])
                by_row.setdefault(r,{}).setdefault(c,[]).append(h)
    if not by_row or formula_sheet is None:return
    max_col=max(c for cols in by_row.values() for c in cols)
    for ri,row in enumerate(formula_sheet.iter_rows(max_row=max(by_row),max_col=max_col),1):
        for c,items in by_row.get(ri,{}).items():
            quarters=quarter_sum(row[c-1].value,ri)
            if quarters:
                for h in items:h['quarter_columns']=sorted(quarters)

def propagate_quarter_units(candidates):
    for hits in candidates.values():
        for h in hits:
            if h['currency'] or not h.get('quarter_columns'):continue
            units={}
            for other in hits:
                if (not other['currency'] or not other['scale'] or other['sheet']!=h['sheet'] or
                    other['label_cell']!=h['label_cell'] or other['period_basis']==h['period_basis'] or
                    not set(h['quarter_columns']).intersection(other.get('quarter_columns',[]))):continue
                units[other['currency'],other['scale']]=other
            if len(units)==1:
                (currency,scale),other=next(iter(units.items()))
                if not h['scale'] or h['scale']==scale:
                    h.update(currency=currency,scale=scale,unit_cell=other['unit_cell'],unit_text='同指标两列均直接加总四个季度，含相同季度单元格',unit_anchors=[h['sheet']+'!'+other['cell'],*other.get('unit_anchors',[])])
