"""Collect original cell evidence for units linked by simple same-column formulas."""
import re
from openpyxl.utils.cell import coordinate_from_string, column_index_from_string

REF = r'\$?([A-Z]{1,3})\$?([1-9][0-9]*)'
DIRECT = re.compile(r'=\+?'+REF, re.I)
DIFFERENCE = re.compile(r'=\+?'+REF+r'([-+])'+REF,re.I)

def trace_units(sheet, formulas, results, year, read_units, normalize):
    missing=[hit for items in results.values() for hit in items if not hit.get('currency') or not hit.get('scale')]
    if not missing or formulas is None:return
    columns={column_index_from_string(coordinate_from_string(h['cell'])[0]) for h in missing}
    labels={}
    explicit={}
    links={}
    section_unit=None
    for row,expressions in zip(sheet.iter_rows(max_row=400,max_col=max(columns)),formulas.iter_rows(max_row=400,max_col=max(columns))):
        filled=[c for c in row if c.value is not None]
        captions=[c for c in filled if c.column<=6 and isinstance(c.value,str) and c.data_type!='e']
        if not captions:continue
        if len(filled)==1:
            caption=captions[0]
            # A subordinate comparison row can be empty for all remaining years.
            if not re.search(r'change|ccange|percent|yoy|qoq',str(caption.value),re.I):
                section_unit=None
            if re.search(r'(?:revenue|sales|收入).{0,24}(?:breakdown|analysis|by|拆分)',caption.value,re.I):
                u=read_units(caption.value)
                if u and u['currency']:section_unit={**u,'unit_cell':caption.coordinate,'unit_text':caption.value}
        for col in columns:
            if len(row)<col:continue
            c=row[col-1]
            if not isinstance(c.value,(int,float)) or '%' in c.number_format:continue
            label=next((t for t in reversed(captions) if t.column<col),None)
            if label is None:continue
            labels[c.coordinate]=(normalize(label.value),c.value)
            row_unit=read_units(label.value)
            if row_unit and row_unit['currency']:
                explicit[c.coordinate]={**row_unit,'unit_cell':label.coordinate,'unit_text':label.value}
            elif section_unit and re.search(r'revenue|sales|收入',label.value,re.I):
                explicit[c.coordinate]=section_unit
            value=expressions[col-1].value
            if isinstance(value,str) and value.startswith('='):links[c.coordinate]=value.replace(' ','')
    def resolve(addr,seen):
        if addr in seen or len(seen)>5:return
        if addr in explicit:return explicit[addr],[addr]
        form=links.get(addr,'')
        direct=DIRECT.fullmatch(form)
        difference=DIFFERENCE.fullmatch(form)
        if direct:
            target=''.join(direct.groups()).upper()
        elif difference and re.fullmatch(r'(?:gaap )?gross (?:profit|margin)|毛利(?:润)?',labels[addr][0]):
            target=(difference[1]+difference[2]).upper()
            cost=(difference[4]+difference[5]).upper()
            if not re.fullmatch(r'(?:total )?(?:group )?(?:revenues?|sales)|营业收入',labels.get(target,('',))[0]):return
            if not re.search(r'^(?:total )?(?:cogs|cost of good|cost of sales|cost of revenue|营业成本)',labels.get(cost,('',))[0]):return
        else:return
        if coordinate_from_string(target)[0]!=coordinate_from_string(addr)[0]:return
        found=resolve(target,seen|{addr})
        if found:return found[0],[addr,*found[1]]
    for hit in missing:
        found=resolve(hit['cell'],set())
        if found and (not hit['scale'] or hit['scale']==found[0]['scale']):
            hit.update(found[0],unit_formula_path=found[1])
