"""Verify currency and scale along direct cell references and reconciled sums."""
import math
import re
from collections import defaultdict, deque
from numbers import Real
from openpyxl.utils.cell import coordinate_to_tuple, get_column_letter

ATOM = re.compile(r"(?:(?:'((?:[^']|'')+)'|([\w.]+))!)?\$?([A-Z]{1,3})\$?([1-9][0-9]*)", re.I)
def operands(expression, sheet):
    if not isinstance(expression, str) or not expression.startswith('='):
        return ()
    text = expression[1:].strip().lstrip('+')
    if text.upper().startswith('SUM(') and text.endswith(')'):
        body = text[4:-1]
        parts = re.split(r'\s*,\s*', body)
    else:
        parts = re.split(r'\s*\+\s*', text)
    result = []
    for part in parts:
        ends = part.strip().split(':')
        if len(ends)>2 or (len(ends)==2 and text[:4].upper()!='SUM('):
            return ()
        match = ATOM.fullmatch(ends[0])
        if not match:
            return ()
        target = (match[1] or match[2] or sheet).replace("''","'").casefold()
        col, first = match[3].upper(), int(match[4])
        last = first
        if len(ends)==2:
            end = ATOM.fullmatch(ends[1])
            if not end or end[1] or end[2] or end[3].upper()!=col:
                return ()
            last=int(end[4])
        if not 0<=last-first<=30:
            return ()
        result.extend((target,f'{col}{r}') for r in range(first,last+1))
    return tuple(result)

def capture(values, formulas, groups, graph):
    if formulas is None:return
    columns = {coordinate_to_tuple(h['cell'])[1] for group in groups.values() for h in group}
    if not columns:return
    name=values.title.casefold()
    for r,(row,expressions) in enumerate(zip(values.iter_rows(max_row=400,max_col=max(columns)),
                                        formulas.iter_rows(max_row=400,max_col=max(columns))),1):
        for col in columns:
            if col>len(row):continue
            value=row[col-1].value
            if not isinstance(value,Real) or isinstance(value,bool) or not math.isfinite(value):continue
            cell=f'{get_column_letter(col)}{r}'
            graph[name,cell]=(value, operands(expressions[col-1].value, name))

def fill_units(groups,graph):
    """Follow explicit source units only. Never cross a multiplier, subtotal mismatch or competing unit annotation."""
    hits=defaultdict(list)
    for items in groups.values():
        for h in items:
            hits[h['sheet'].casefold(),h['cell']].append(h)
    inferred=defaultdict(dict)
    for key, items in hits.items():
        for anchor in items:
            if not (anchor['currency'] and anchor['scale']) or anchor['corroboration_only']:continue
            unit=(anchor['currency'],anchor['scale'])
            pending=deque([(key,(key,))])
            visited={key}
            while pending:
                parent,path=pending.popleft()
                value, refs=graph.get(parent,(None,()))
                if len(path)>5 or not refs or not all(k in graph for k in refs):continue
                if not math.isclose(value,sum(graph[k][0] for k in refs),abs_tol=1e-8,rel_tol=1e-9):continue
                for k in refs:
                    if k in visited:continue
                    if any((h['currency'] and h['currency']!=unit[0]) or (h['scale'] and h['scale']!=unit[1]) for h in hits.get(k,())):continue
                    visited.add(k)
                    route=(*path,k)
                    if k in hits:
                        proof=[f'{anchor["sheet"]}!{anchor["unit_cell"]}',*[f'{s}!{c}' for s,c in route]]
                        inferred[k].setdefault(unit,proof)
                    pending.append((k,route))
    for key, choices in inferred.items():
        if len(choices)!=1:continue
        (cur,scale),proof=next(iter(choices.items()))
        for h in hits[key]:
            if h['currency'] and h['scale']:continue
            h.update(currency=cur,scale=scale,unit_cell=proof[0],unit_text='直接引用或逐项加总，与已标明单位的原表金额勾稽一致',unit_anchors=proof)
