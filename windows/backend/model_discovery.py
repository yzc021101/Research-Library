"""Select active workbook identities without scanning unrelated workbooks or their bodies."""
import re
import unicodedata
from pathlib import Path

BROKERS = (
    ('高盛','goldman sachs','gs'), ('摩根士丹利','大摩','morgan stanley','ms'),
    ('瑞银','ubs'), ('花旗','citigroup','citi'),
)

def normal(text):
    return unicodedata.normalize('NFKC',str(text)).casefold().strip()

def contains(haystack, needle):
    parts=re.findall(r'[a-z0-9]+|[\u3400-\u9fff]+',normal(needle))
    if not parts:return False
    pattern=r'[\W_]*'.join(map(re.escape,parts))
    if parts[0].isascii():pattern=r'(?<![a-z0-9])'+pattern
    if parts[-1].isascii():pattern+=r'(?![a-z0-9])'
    return bool(re.search(pattern,normal(haystack)))

def select_models(docs,company_terms,institution=None,doc_id=None):
    if not isinstance(company_terms,(list,tuple)):raise ValueError('请提供公司或模型名称列表')
    terms=[normal(term) for term in company_terms if isinstance(term,str) and term.strip()]
    brokers=next((g for g in BROKERS if normal(institution) in g),[institution]) if institution else []
    choices={}
    for d in docs:
        if d.get('file_format','').lower() not in ('xls','xlsx','xlsm'):continue
        if d.get('citation_status') not in ('current','indexed') or not d.get('original_path'):continue
        if doc_id and d['doc_id']!=doc_id:continue
        name=d['file_name']
        company_fields=[name,d.get('title',''),str(d.get('companies') or '')]
        if terms and not any(contains(field,t) for t in terms for field in company_fields):continue
        if brokers and not any(contains(field,b) for b in brokers for field in (name,d.get('institution') or '')):continue
        if not terms and not doc_id:continue
        choices[d['doc_id']]={'doc_id':d['doc_id'],'file_name':name,'original_path':d['original_path'],'sha256':d.get('sha256'),'institution':d.get('institution')}
    return sorted(choices.values(),key=lambda d:(normal(d['file_name']),d['doc_id']))

def query_library(docs,company_terms,metric,year,institution=None,doc_id=None,period_basis=None):
    if not isinstance(metric,str) or not metric.strip() or not isinstance(year,int) or not 2000<=year<=2099:
        raise ValueError('请明确指标和年度')
    if period_basis not in (None,'FY','CY'):raise ValueError('年度口径可选 FY 或 CY')
    choices=select_models(docs,company_terms,institution,doc_id)
    public=[{key:d[key] for key in ('doc_id','file_name','institution')} for d in choices]
    if len(choices)!=1:
        return {'status':'select_model' if choices else 'no_matching_workbook','count':len(choices),'documents':public}
    selected=choices[0]
    from hashlib import file_digest
    path=Path(selected['original_path'])
    if not path.is_file():return {'status':'source_changed_or_missing','document':public[0]}
    before=path.stat()
    with path.open('rb') as handle:
        if file_digest(handle,'sha256').hexdigest()!=selected['sha256']:
            return {'status':'source_changed_or_missing','document':public[0]}
    canonical={'营业收入':'公司总收入','总营业收入':'公司总收入','营业总收入':'公司总收入','收入':'公司总收入','营收':'公司总收入','总收入':'公司总收入','total revenue':'公司总收入','revenue':'公司总收入','毛利':'毛利润','gross profit':'毛利润'}.get(normal(metric),metric.strip())
    import json
    import os
    import subprocess
    from paths import worker_command
    try:
        job = subprocess.run(worker_command("model_metric_worker"),
                             input=json.dumps([str(path),canonical,year,period_basis]).encode("ascii"),
                             capture_output=True, timeout=90,
                             env={**os.environ,"OPENBLAS_NUM_THREADS":"1","OMP_NUM_THREADS":"1"})
        if job.returncode:
            return {"status":"workbook_unreadable","document":public[0]}
        result = json.loads(job.stdout)
    except subprocess.TimeoutExpired:
        return {"status":"lookup_timeout","document":public[0]}
    after=path.stat()
    if (before.st_ino,before.st_size,before.st_mtime_ns)!=(after.st_ino,after.st_size,after.st_mtime_ns):
        return {'status':'source_changed_or_missing','document':public[0]}
    if result['status']=='matched' and (not result['evidence']['scale'] or not result['evidence']['currency']):
        result['status']='unit_unconfirmed'
    return {**result,'document':public[0]}
