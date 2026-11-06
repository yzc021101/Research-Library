"""Find annual financial model metrics and their original cell evidence."""
import datetime as dt
import re
from openpyxl.utils import get_column_letter
from model_workbook import sheet_pairs
from unit_evidence import trace_units
from sheet_context import additive_amount, revenue_mix_columns, known_section, apply_statement_units, note_quarters, propagate_quarter_units

from formula_units import capture, fill_units

def norm(value):
    value=re.sub(r'^\s*[一二三四五六七八九十]+、\s*','',str(value))
    if re.match(r'^\s*其中[：:]\s*营业成本\s*$',value):
        value='营业成本'
    return ' '.join(re.findall(r'[a-z0-9]+|[\u4e00-\u9fff]+', str(value).casefold()))

def period(cell):
    value, fmt = cell.value, cell.number_format.lower().split(';')[0]
    if isinstance(value, dt.date):
        # A December or January date alone does not distinguish Q4 from FY.
        if not fmt.startswith('yyyy') or 'm' in fmt or 'd' in fmt:
            return None
        return value.year
    chinese_annual=re.fullmatch(r'(20\d{2})\s*年?\s*(?:年报|年度报告|全年)',str(value).strip())
    if chinese_annual:return int(chinese_annual[1])
    short = re.fullmatch(r'(?:FY|CY)[\s’\x27-]*(\d{2})[AEF]?',str(value).strip(),re.I)
    if short:return 2000+int(short[1])
    match = re.fullmatch(r'(?:(?:FY|CY)[\s’\x27-]*)?(20\d{2})(?:[AEF])?', str(value).strip(), re.I)
    return int(match[1]) if match else None

def units(label):
    text = str(label).lower()
    text = re.sub(r"\b(rmb|cny|hkd|usd|eur|krw|twd|ntd|w|us\$|nt\$)\s*['’]?\s*(m|mn|bn|mil)\b",
                  lambda m: ('krw' if m[1]=='w' else m[1])+' '+('mn' if m[2] in ('m','mil') else m[2]),text)
    scale = re.search(r"\b(millions?|mn|mm|billions?|bn|thousands?)\b|['’]000\b|百万|千元|亿元", text)
    if not scale:
        return None
    token = scale[0]
    multiplier = (1000 if token.startswith(('thousand', "'", '’','千')) else
                  1e8 if token=='亿元' else 1e9 if token.startswith(('bil','bn')) else 1e6)
    currency = re.search(r'\b(?:nt|us)\$|\b(usd|rmb|cny|hkd|eur|gbp|krw|won|ntd|twd|dollars?)\b|人民币|美元|\$', text)
    code = currency[0].upper() if currency else None
    return {'scale': int(multiplier), 'currency': {'NT$':'TWD','NTD':'TWD','DOLLARS':'$','DOLLAR':'$','WON':'KRW','US$':'USD','RMB':'CNY','人民币':'CNY','美元':'USD'}.get(code,code)}

# Row semantics and annual series identify a statement, even on arbitrarily named tabs.
TITLE = re.compile(r'income statements?|statements? of (?:income|operations)|profit and loss|earnings model|损益表|利润表', re.I)
COST = re.compile(r'^(?:total )?(?:cost of (?:sales|revenues?|goods sold)|cogs)|营业成本', re.I)
GROSS = re.compile(r'^(?:total |gaap )?gross (?:loss )?profit|^gross margin$|^毛利(?:润)?$|^毛利润', re.I)
OPERATING = re.compile(r'^(?:total |gaap )*(?:opex|operating (?:income|profit|expenses)|income from operations|net (?:income|profit)|营业利润|净利润)', re.I)

def descriptive_label(labels):
    if len(labels)>1 and labels[1].column==labels[0].column+1:
        left,right=labels[:2]
        if (left.column==1 and re.fullmatch(r'[A-Z][A-Za-z0-9_]{0,9}',left.value.strip())
                and (GROUP.fullmatch(norm(right.value)) or GROSS.search(norm(right.value))
                     or COST.search(norm(right.value)) or any(norm(right.value)==norm(a) for group in ALIASES.values() for a in group))):
            return right
        if ((left.value.strip().islower() and re.fullmatch(r'[a-z][a-z0-9_]{0,16}',left.value.strip())) or
            (left.column<=2 and norm(left.value)==norm(right.value)) or
            (left.column==1 and re.search(r'revenue|sales|收入|毛利',right.value,re.I) and
             re.search(r'revenue|sales|收入|毛利',left.value,re.I))):
            return labels[1]
    return labels[0]

COMPANY_FORECAST = re.compile(r'(?:本公司|公司|合并).{0,8}(?:营业总?收入|营业收入|营收).{0,14}(?:情况|预测|净利润)')
SCENARIO = re.compile(r'(?:悲观|中性|乐观|基准|上行|下行|bear(?: case)?|base(?: case)?|bull(?: case)?)',re.I)

def sheet_profile(sheet):
    marks={}
    summaries={}
    repeated_forecasts=False
    for i,row in enumerate(sheet.iter_rows(max_row=240,max_col=360),1):
        if i<=12:
            forecast_labels=[str(c.value).strip().upper() for c in row]
            repeated={a for a,b,c in zip(forecast_labels,forecast_labels[1:],forecast_labels[2:])
                      if a==b==c and re.fullmatch(r'FY[0-9]{2,4}E',a)}
            if len(repeated)>=2:
                repeated_forecasts=True
            if repeated_forecasts and any(re.search(r'adoption rate|采用率|情景假设|sensitivity',t,re.I) for t in forecast_labels):
                marks.setdefault('scenario_table',i)
        if i<=12 and len({norm(c.value) for c in row if isinstance(c.value,str) and SCENARIO.fullmatch(c.value.strip())})>=2:
            marks.setdefault('scenario_table',i)
        labels=[c for c in row[:12] if isinstance(c.value,str) and c.data_type!='e' and c.value.strip()]
        years={period(c) for c in row if c.value is not None}
        if any(isinstance(y,int) and y+1 in years and y+2 in years for y in years):
            marks.setdefault('years',i)
        for c in labels:
            t=norm(c.value)
            if COMPANY_FORECAST.search(str(c.value)) and '可比' not in str(c.value):
                marks.setdefault('forecast',c.coordinate)
            if (TITLE.search(t) or t=='p l' or str(c.value).strip().upper()=='P&L') and len(t)<90:marks.setdefault('title',c.coordinate)
            if (GROUP.fullmatch(t) or economic_section(c.value)=='revenue') and not NEG.search(t):
                marks.setdefault('revenue',c.coordinate)
                summaries[i]='revenue'
            if COST.search(t):
                marks.setdefault('cost',c.coordinate)
                summaries[i]='cost'
            if GROSS.search(t) and not NEG.search(t):
                marks.setdefault('gross',c.coordinate)
                summaries[i]='profit'
            if OPERATING.search(t):marks.setdefault('operating',c.coordinate)
            if not NEG.search(c.value) and units(c.value):marks.setdefault('unit',c.coordinate)
    statement='years' in marks and 'revenue' in marks and (
        ('title' in marks and any(k in marks for k in ('gross','cost','operating')))
        or ('gross' in marks and 'operating' in marks and ('unit' in marks or 'cost' in marks)))
    return statement,marks,summaries

NEG = re.compile(r'\b(growth|yoy|qoq|margin|as a|mix|ttm|cagr|multiple|share of|cost of|per user|per share|expenses?)\b|%|同比|环比|占比|毛利率',re.I)
GROUP = re.compile(r'(?:total )?(?:consolidated |gaap |gross )*(?:total )?(?:net )?(?:sales revenues|revenues?|sales)(?: gross| gaap)?|gross consolidated revenue|营业总收入|营业收入|总营收|主营业务收入')
SEGMENT_SECTION = re.compile(r'segmental|by segment|by end market|by product|by business|分部|分产品',re.I)
REVENUE_CONTEXT = re.compile(r'revenue|sales|营收|收入',re.I)
METRICS = {'公司总收入':'company','毛利润':'gross_profit','总毛利':'gross_profit','净收入':'net_revenue'}
ALIASES = {'交易收入':['transaction revenue'],'订阅及服务收入':['subscription and services revenue'],
           '云收入':['google cloud','cloud-based deployment'],'本地部署收入':['on-premise deployment'],
           '数据中心收入':['data center','data center revenue','data center revenues','data center group','datacenter','HPC & Cloud / Datacenter'],
           '游戏收入':['gaming','gaming revenue','gaming revenues','Gaming (Gaming GPU + Tegra Gaming)'],
           'DRAM收入':['DRAM','DRAM revenue','DRAM sales','DRAM (& HBM) revenue','DRAM (& HBM)'],'NAND收入':['NAND','NAND revenue','NAND sales','NAND / SDC'],
           '半导体收入':['semiconductor','semiconductors','device solutions','semiconductor revenue'],
           '移动业务收入':['mobile','mobile experience','mobile communications','mobile revenue'],
           '存储芯片收入':['Memory','Memory chips','存储芯片','存储器'],
           '微控制器收入':['MCU','微控制器','微控制器芯片'],
           '交换芯片收入':['以太网交换芯片','交换芯片'],
           'AI原生产品收入':['AI-native products','2C: AI-native products | MaaApp'],
           '版税收入':['Royalties','Royalty','Royalty revenue'],'许可收入':['License','Licensing','License and other revenue','License and Other'],
           '高性能计算收入':['HPC','High Performance Computing'],'开放平台收入':['Open API platform','Open API platform and other AI-based enterprise services','Open Platform','Open platform and API','Open Platform and other AI-based enterprise services','2B: Open Platform | MaaS'],
           '网络业务收入':['Networking','Networking / Photonic Solutions'],
           '云与网络收入':['Cloud & Networking'],'服务收入':['Services','Service Revenue','Litho Service','Service (CSBG)'],
           'iPhone收入':['iPhone','iPhone revenue'],'硬件收入':['Hardware','hardware revenue','GAAP hardware revenue (less contra revs)'],
           '有源器件收入':['有源器件','Active components','Active'],
           '无源器件收入':['无源器件','Passive components','Passive'],
           '半导体系统收入':['Semiconductor Systems'],'NOR收入':['NOR','NOR Flash','NOR revenue'],
           '光伏设备收入':['Photovoltaic manufacturing','光伏设备','光伏设备收入','光伏设备及整体解决方案']}

def classify(query,label,sheet,section,recent,statement,next_subtotal):
    t=norm(label)
    if NEG.search(str(label)) and not (METRICS.get(query)=='gross_profit' and t=='gross margin'):
        return None
    kind=METRICS.get(query,'segment')
    if kind=='company':
        explicit=('consolidated' in t or 'gaap' in t) and 'net consolidated' not in t
        if not statement or not GROUP.fullmatch(t) or (not explicit and SEGMENT_SECTION.search(section)):
            return None
        if t in ('net revenue','total net revenue'): return None
        return (105 if explicit else 86 if 'total' in t else 74),kind
    if kind=='gross_profit':
        if (re.fullmatch(r'(?:total )?(?:gaap )?gross (?:loss )?profits?(?: gaap| pre tax| post tax)?',t) or t in ('gross margin','毛利润','毛利')) and statement and not SEGMENT_SECTION.search(section):
            return (100 if 'gaap' in t else 90),kind
        return None
    if kind=='net_revenue':
        if t in ('net revenue','total net revenue','net consolidated revenue') and (statement or 'revenue' in norm(sheet)):
            return 90,kind
        return None
    aliases={norm(x) for x in [query,*ALIASES.get(query,[])]}
    if query.endswith('收入'):
        aliases.add(norm(query[:-2]))
    aliases.update(x+' '+suffix for x in list(aliases) if not REVENUE_CONTEXT.search(x) for suffix in ('revenue','sales','revenues'))
    t=re.sub(r'^total | (?:in )?(?:usd |rmb )?(?:mn|mm|millions)$','',t).strip()
    if t not in aliases: return None
    if next_subtotal in ('profit','cost') and not REVENUE_CONTEXT.search(t) and 'revenue block' not in recent:return None
    if next_subtotal=='revenue': return 95,kind
    if 'revenue block' not in recent and not REVENUE_CONTEXT.search(t) and any(re.search(r'gross (?:profit|margin)|cost of',x,re.I) for x in recent[-3:]):
        return None
    if REVENUE_CONTEXT.search(t) or REVENUE_CONTEXT.search(' '.join([sheet,section,*recent])):
        return 90,kind

def economic_section(text):
    label=norm(re.sub(r'\([^)]*\)\s*$', '', str(text)))
    if re.search(r'^(?:capex|asp|shipments?|volume|sequential growth|revenue mix|gross margin|gross profits?|costs?|opex|operating income|yoy|qoq|market share)\b', label):
        return 'other'
    if re.fullmatch(r'(?:segment|segmental|business|product) (?:sales|revenues?)(?: model| breakdown)?', label):
        return 'revenue'
    if re.match(r'^(?:(?:segment|total) )?(?:sales|revenue) (?:by |drivers by |breakdown|analysis|summary)',label):
        return 'revenue' 
    if re.search(r'^(?:total )?(?:gross profit|cogs|cost of |operating profit|operating expenses|op$)|主营业务成本|主营业务毛利',label):
        return 'other'
    if (GROUP.fullmatch(label) or re.fullmatch(r'(?:new )?segment(?:ation|al)? revenue|revenue (?:summary|breakdown|by segment)|sales by segment|income statement(?: ifrs| gaap)?',label)
        or re.fullmatch(r'主营业务收入|收入拆分',label)):
        return 'revenue'
    if re.search(r'(?:revenue|sales|收入).{0,10}(?:mix|growth|占比|增速)|毛利率',label):
        return 'other'
    return None

def scan(sheet, formula_sheet, queries, year, statement, marks, summaries):
    # Budget bounds the experimental scan. Stale OOXML worksheet dimensions are common.
    result={q:[] for q in queries}
    headers={}
    basis={}
    basis_banners={}
    fiscal_banners={}
    explicit_fiscal={}
    companion_years={}
    quarter_totals={}
    quarter_rows={}
    mix_quarters={}
    ratio_block=False
    reporting_basis=None
    scenario_headers={}
    forecast=None
    revision_row=0
    revision_span=None
    revenue_amounts={}
    cost_amounts={}
    formula_iter=None
    formula_index=0
    sheet_unit=None
    local_unit=None
    section=''
    recent=[]
    economic=None
    segment_parent=None
    last_measure=None
    for ri,row in enumerate(sheet.iter_rows(max_row=400,max_col=360),1):
        cells=[c for c in row if c.value is not None]
        if not cells: continue
        for cell in cells:
            if not isinstance(cell.value,str):continue
            if SCENARIO.fullmatch(cell.value.strip()):
                scenario_headers[cell.column]=(ri,cell)
            if COMPANY_FORECAST.search(cell.value) and '可比' not in cell.value:
                forecast=(ri,cell)
        revised=next((c.column for c in cells if norm(c.value) in ('revised','current estimates','new estimates','修订后')),None)
        previous=next((c.column for c in cells if norm(c.value) in ('previous','previous estimates','old estimates','修订前')),None)
        if revised and previous and revised<previous:
            revision_row=ri
            revision_span=(revised,previous)
        for c in cells:
            if str(c.value).strip().upper() in ('CY','FY','FISCAL YEAR','CALENDAR YEAR'):
                basis_banners[c.column]=(ri, 'FY' if str(c.value).strip().upper() in ('FY','FISCAL YEAR') else 'CY')
        for c in cells:
            if re.fullmatch(r'(?:[1-4]Q|Q[1-4])(?:[0-9]{2,4})?[AEF]?',str(c.value).strip(),re.I):
                quarter_rows[c.column]=ri
                headers.pop(c.column,None)
        annual=[(c,period(c)) for c in cells if period(c) is not None]
        years={y for c,y in annual}
        # Require a series, so a financial value such as 2027 is not treated as a year.
        has_year_series=any(y+1 in years and y+2 in years for y in years)
        # A financial row can also contain several integer amounts between 2000 and 2099.
        number_cells=[c for c in cells if isinstance(c.value,(int,float,dt.date))]
        year_header=has_year_series and (len(annual)>=len(number_cells)*0.45 or
                    any(basis_banners.get(c.column,(-20,None))[0]==ri-1 for c,y in annual) or
                    (sum(isinstance(c.value,(str,dt.date)) for c,y in annual)>=3))
        if year_header:
            fiscal={c.column:(c,y) for c,y in annual if re.match(r'^FY',str(c.value).strip(),re.I)}
            if len(fiscal)>=3:
                explicit_fiscal=fiscal
                companion_years={}
            elif explicit_fiscal:
                overlapping={c.column:y for c,y in annual if c.column in explicit_fiscal and
                             not re.match(r'^(?:FY|CY)',str(c.value).strip(),re.I)}
                shifts={explicit_fiscal[col][1]-y for col,y in overlapping.items()}
                near=ri-next(iter(explicit_fiscal.values()))[0].row<=3
                if len(overlapping)>=3 and near and shifts in ({1},{-1}):
                    companion_years=overlapping
                if len(overlapping)>=3 and overlapping==companion_years:
                    # Same columns have a short year label and an explicit, shifted fiscal year.
                    # Repeated section headers often link to the short labels in the top block.
                    annual=[explicit_fiscal[c.column] if c.column in overlapping else (c,y) for c,y in annual]
            prior=headers
            year_at={c.column:y for c,y in annual}
            headers={}
            for c,y in annual:
                if y!=year or ri-quarter_rows.get(c.column,-10)<=2:continue
                if revision_span and ri-revision_row<=2 and not revision_span[0]<=c.column<revision_span[1]:continue
                # A year printed above consecutive columns may span quarters or scenarios.
                repeated=year_at.get(c.column-1)==y or year_at.get(c.column+1)==y
                if repeated and isinstance(c.value,(int,float)) and c.column not in prior:continue
                headers[c.column]=c
            for col,c in list(headers.items()):
                old=prior.get(col)
                if old and ri-old.row<=2 and isinstance(c.value,(int,float)) and re.match(r'(?:FY|CY)',str(old.value),re.I):
                    headers[col]=old
            for col,c in headers.items():
                banner_pos=max((k for k,(r,b) in basis_banners.items() if k<=col and 0<=ri-r<=2),default=None)
                banner_row,banner=basis_banners.get(banner_pos,(-10,None))
                basis[col]='FY' if 'FY' in (str(c.value)+c.number_format).upper() else 'CY' if str(c.value).upper().startswith('CY') else banner if ri-banner_row<=2 else None
        for c,y in annual:
            if y==year and re.fullmatch(r'FY\s*20\d{2}',str(c.value),re.I):
                fiscal_banners[c.column]=c
        for col,h in fiscal_banners.items():
            if ri-h.row not in (1,2) or col+4>len(row):continue
            quarter_labels=[str(row[col-1+i].value).strip().upper() for i in range(4)]
            if all(re.fullmatch(f'Q{i}[AEF]?',v) for i,v in enumerate(quarter_labels,1)) and re.match(r'FY\s*20',str(h.value),re.I):
                quarter_totals[col+4]=h
                headers.pop(col,None)

        numeric_row=any(isinstance(x.value,(int,float)) for x in cells)
        for c in cells:
            if c.column>12 or not isinstance(c.value,str):continue
            u=units(c.value)
            if u and not re.search(r'number of|shares|users|customers|股数|数量|销量',str(c.value).split('except')[0],re.I) and (ri<=12 or len(cells)==1) and not NEG.search(str(c.value).split('except')[0]) and not re.search('users|units sold|volume',c.value,re.I):
                entry={**u,'unit_cell':c.coordinate,'unit_text':c.value}
                if ri<=12:
                    if not sheet_unit or (sheet_unit['currency'] is None and not numeric_row):sheet_unit=entry
                elif not numeric_row and len(str(c.value))<70 and economic_section(c.value)=='revenue' and u['currency']:
                    local_unit=entry
                elif not numeric_row and u['currency'] and re.fullmatch(r"[()\[\]\s$'’.,]*(?:(?:amounts? |figures? )?in |单位[：:]?\s*)?(?:us\$|nt\$|rmb|usd|cny|ntd|twd|hkd|krw|eur|gbp|人民币|美元|\$)\s*(?:in )?['’]?(?:000|mn|mm|m|bn|millions?|billions?|thousands?|百万元|千元|亿元)[)\]\s.]*", c.value, re.I):
                    local_unit=entry
        labels=[c for c in cells if c.column<=12 and isinstance(c.value,str) and c.data_type!='e' and len(c.value.strip())>1 and period(c) is None]
        label=descriptive_label(labels) if labels else None
        numeric=[c for c in cells if isinstance(c.value,(int,float)) and not isinstance(c.value,bool)]
        if label and not numeric and not annual:
            section=str(label.value)
            basis_label=norm(label.value)
            if basis_label in ('core','gaap','non gaap','adjusted','reported','ifrs'):
                reporting_basis=(basis_label,label.coordinate)
            elif economic_section(label.value) or basis_label in ('segment','segments','kpi'):
                reporting_basis=None
        if label and (year_header or not numeric) and economic_section(label.value)=='revenue':
            section=label.value
            last_measure='revenue'
            economic='revenue'
        if year_header:
            mix_quarters = revenue_mix_columns(label.value, cells, year) if label else {}
            ratio_block = bool(label and re.search(r'\bmix\b|\bgrowth\b|占比|增速', label.value, re.I) and not mix_quarters)
            if mix_quarters:
                section = label.value
            continue
        if label and not numeric:
            mix_quarters = {}
            ratio_block = bool(re.search(r'\bmix\b|\bgrowth\b|占比|增速', label.value, re.I))
        # Apply only explicit column headers. A following quarter subheader supersedes a merged year banner.
        for c in cells:
            if c.column in headers and ri-headers[c.column].row<=2:
                if re.fullmatch(r'(?:[1-4]Q\d*|Q[1-4]\d*|MAR|JUN|SEP[T]?|DEC)[AEF]?',str(c.value).strip(),re.I) or (c.value in (1,2,3,4) and ri==headers[c.column].row+1 and sum(x.value in (1,2,3,4) for x in numeric)>=4):
                    headers.pop(c.column)
        if label is None:continue
        previous_economic=economic
        economic=economic_section(label.value) or economic
        if not numeric:
            parent_query=known_section(label.value,ALIASES.keys() | (set(queries)-set(METRICS)),ALIASES,norm)
            if parent_query:
                segment_parent=(parent_query,label.coordinate,str(label.value))
            elif segment_parent and (economic_section(label.value) or re.match(r'^(?:[A-Z]{2,8}|[A-Z][a-z]{2,}(?: business)?)$',label.value.strip())):
                segment_parent=None
            continue
        current=norm(label.value)
        if not NEG.search(label.value):
            if GROUP.fullmatch(current) or re.search(r'(?:segment|consolidated) revenues?|(?:营收|收入)拆分',current):
                last_measure='revenue'
            elif COST.search(current) or GROSS.search(current) or OPERATING.search(current) or re.search(r'^(?:capex|operating loss)',current):
                last_measure='other'
        if GROUP.fullmatch(norm(label.value)) and not SEGMENT_SECTION.search(section):
            revenue_amounts.update({c.column:c.value for c in numeric})
        if COST.search(norm(label.value)):
            cost_amounts.update({c.column:c.value for c in numeric})
        for query in queries:
            next_subtotal=next((summaries[j] for j in range(ri+1,ri+5) if j in summaries),None)
            context=recent[-8:]+(['revenue block'] if previous_economic=='revenue' else [])
            scored=classify(query,label.value,sheet.title,section,context,statement,next_subtotal)
            if mix_quarters and query not in METRICS:
                scored=classify(query,label.value,sheet.title,'revenue breakdown',['revenue block'],statement,'revenue')
            local_forecast=(forecast and 0 < ri-forecast[0] <= 5 and
                            any(forecast[0] < h.row < ri for h in headers.values()))
            if (not scored and local_forecast and METRICS.get(query)=='company'
                    and str(label.value).strip() in ('营业收入','营业总收入','公司总收入')):
                scored=(85,'company')
            caption=label.value
            if (not scored and query not in METRICS and last_measure=='revenue' and statement
                    and classify(query,label.value,sheet.title,'revenue breakdown',['revenue block'],statement,'revenue')):
                scored=(88,'segment')
            inherited=(segment_parent and query==segment_parent[0] and
                       re.fullmatch(r'(?:[A-Z]{1,6} )?(?:Revenue|Sales|营业收入|销售收入)',label.value.strip(),re.I))
            if inherited:
                scored=(98,'segment')
                caption=segment_parent[2]+' / '+label.value.strip()
            label_end=label.column
            if len(labels)>=2 and labels[1].column==labels[0].column+1:
                combined=f'{labels[0].value.strip()} / {labels[1].value.strip()}'
                if norm(combined) in {norm(alias) for alias in ALIASES.get(query,[])}:
                    scored=classify(query,combined,sheet.title,section,context,statement,next_subtotal)
                    caption=combined
                    label_end=labels[1].column
            corroboration=False
            if not scored and not statement and METRICS.get(query) in ('company','gross_profit'):
                # A segment schedule can repeat a consolidated GAAP subtotal.
                # Use it only to check the primary statement's unit.
                t=norm(caption)
                canonical=(METRICS.get(query)=='company' and t in ('net revenue gaap','consolidated total revenue','gaap revenue')) or (METRICS.get(query)=='gross_profit' and t in ('gaap gross profit','gross profit gaap'))
                if canonical:
                    scored=(0,METRICS[query])
                    corroboration=True
            if segment_parent and METRICS.get(query)=='company':continue
            if not scored:continue
            if norm(label.value)=='gross margin' and not any(COST.search(x) for x in recent[-7:]):
                continue
            score,scope=scored
            if scope in ('company','gross_profit') and 'title' in marks:
                score+=15
            if scope=='gross_profit' and marks.get('cost') and marks.get('operating'):
                cost_row=int(re.search(r'\d+',marks['cost'])[0])
                operating_row=int(re.search(r'\d+',marks['operating'])[0])
                if cost_row < ri < operating_row:
                    score+=12
            if scope=='segment' and ratio_block:
                continue
            if scope=='segment' and not mix_quarters:
                if not inherited and last_measure!='revenue' and previous_economic=='other' and next_subtotal!='revenue' and not REVENUE_CONTEXT.search(label.value):
                    continue
                if previous_economic=='revenue' or next_subtotal=='revenue':score+=8
                if economic_section(section)=='revenue':score+=5
                if 'title' in marks and previous_economic=='revenue':score+=4
                if re.search(r'capex|capital expenditure|gross profit|growth|operating profit|shipments?|gross margin|average selling price',section,re.I) and economic_section(section)!='revenue' and previous_economic!='revenue':
                    continue
                if statement and marks.get('gross') and ri<int(re.search(r'\d+',marks['gross'])[0]):score+=8
            if scope=='company':
                top_block_end=min((r for r,role in summaries.items() if role in ('cost','profit')),default=None)
                if top_block_end and ri<top_block_end:
                    score+=12
                elif top_block_end and norm(label.value) in ('revenue','revenues','sales'):
                    continue
            for c in numeric:
                if norm(caption)=='gross margin':
                    revenue=revenue_amounts.get(c.column)
                    cost=cost_amounts.get(c.column)
                    if revenue is None or cost is None or abs(revenue-abs(cost)-c.value)>max(0.01,abs(revenue)*1e-6):continue
                h=headers.get(c.column)
                inferred=False
                if h is None and formula_sheet is not None and c.column in quarter_totals:
                    # Validate the saved annual cell against its four quarter columns.
                    if formula_iter is None:
                        formula_iter=formula_sheet.iter_rows(max_row=400,max_col=360)
                    while formula_index<ri:
                        formula_row=next(formula_iter)
                        formula_index+=1
                    addr=lambda col:get_column_letter(col)+str(ri)
                    expected=f'=SUM({addr(c.column-4)}:{addr(c.column-1)})'
                    if str(formula_row[c.column-1].value).replace('$','').replace(' ','').upper()==expected:
                        h=quarter_totals[c.column]
                        inferred=True
                if h is None or h.row>=ri or c.column<=label.column or '%' in c.number_format:continue
                if scope=='segment' and mix_quarters:
                    if formula_sheet is None:
                        continue
                    if formula_iter is None:
                        formula_iter=formula_sheet.iter_rows(max_row=400,max_col=360)
                    while formula_index<ri:
                        formula_row=next(formula_iter)
                        formula_index+=1
                    if not additive_amount(formula_row[c.column-1].value,c,row,mix_quarters):
                        continue
                if any(isinstance(x.value,str) and x.data_type!='e' and x.column>label_end and x.column<c.column and len(x.value.strip())>2 and not re.fullmatch(r'(?:n/?a|nm|n/m|n\.m\.|--|not meaningful)',x.value.strip(),re.I) and re.search('[a-zA-Z\u4e00-\u9fff]',x.value) for x in cells):
                    continue  # adjacent side-by-side table has its own row label
                row_unit=units(label.value)
                if row_unit:
                    row_unit={**row_unit,'unit_cell':label.coordinate,'unit_text':label.value}
                local_caption_unit=None
                if local_forecast:
                    unit=units(forecast[1].value)
                    if unit:local_caption_unit={**unit,'unit_cell':forecast[1].coordinate,'unit_text':forecast[1].value}
                scenario=scenario_headers.get(c.column)
                if scenario and abs(scenario[0]-h.row)>2:scenario=None
                u=row_unit or local_caption_unit or local_unit or sheet_unit or {'scale':None,'currency':None,'unit_cell':None,'unit_text':None}
                result[query].append(dict(sheet=sheet.title,cell=c.coordinate,value=c.value,year=year,period_basis="FY" if inferred else basis.get(c.column),four_quarter_sum=inferred,year_cell=h.coordinate,year_label=str(h.value),scenario=scenario[1].value if scenario else None,year_format=h.number_format,reporting_basis=reporting_basis[0] if reporting_basis else None,basis_cell=reporting_basis[1] if reporting_basis else None,label=caption,label_cell=label.coordinate,scope=scope,**u,statement_signals=marks,corroboration_only=corroboration,score=score+8*statement))
        recent.append(str(label.value))
    trace_units(sheet,formula_sheet,result,year,units,norm)
    note_quarters(formula_sheet,result)
    return result

def lookup(path, queries, year, period_basis=None):
    requested=list(queries)
    queries=list(dict.fromkeys([*requested,'公司总收入','毛利润']))
    candidates={q:[] for q in queries}
    graph={}
    with sheet_pairs(path) as sheets:
        for sheet,formula_sheet in sheets:
            if sheet.sheet_state!='visible':continue
            statement,marks,summaries=sheet_profile(sheet)
            auxiliary='years' in marks and ('revenue' in marks or 'forecast' in marks or re.search(r'rev|driver|segment|收入|分部',sheet.title,re.I))
            if not statement and not auxiliary:continue
            groups=scan(sheet,formula_sheet,queries,year,statement,marks,summaries)
            capture(sheet,formula_sheet,groups,graph)
            for q,hits in groups.items():
                candidates[q].extend(hits)
    fill_units(candidates,graph)
    apply_statement_units(candidates)
    propagate_quarter_units(candidates)
    for q in requested:
        all_hits=candidates[q]
        hits=[x for x in all_hits if not x['corroboration_only'] and (period_basis is None or x['period_basis']==period_basis)]
        ordinary=[x for x in hits if 'scenario_table' not in x['statement_signals']]
        if ordinary:
            hits=ordinary
        hits.sort(key=lambda x:(-x['score'],not bool(x['scale'])))
        if not hits: yield q,{'status':'no_confirmed_match'};continue
        best=hits[0]
        if not ordinary:
            yield q,{'status':'scenario_only','evidence':best,'alternatives':hits[1:4]}
            continue
        conflicts=[x for x in all_hits if x['sheet']!=best['sheet'] and best['value'] and
                   abs(x['value']-best['value'])<1e-8*abs(best['value']) and x['currency'] and
                   best['currency'] and x['scale'] and best['scale'] and (x['currency'],x['scale'])!=(best['currency'],best['scale'])]
        if conflicts:
            yield q,{'status':'unit_conflict','evidence':best,'alternatives':conflicts[:3]}
            continue
        tied=[x for x in hits if x['score']==best['score'] and (x['scale']!=best['scale'] or x['currency']!=best['currency'] or abs(x['value']-best['value'])>1e-7*max(1,abs(best['value'])))]
        yield q,{'status':'ambiguous' if tied else 'definition_review' if best.get('reporting_basis') in ('core','adjusted','non gaap') else 'review_zero' if best['value']==0 else 'matched','evidence':best,'alternatives':tied[:3]}

