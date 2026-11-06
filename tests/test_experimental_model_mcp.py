"""Black-box local stdio MCP test using an isolated library and two invented workbooks."""
import json
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

from openpyxl import Workbook

SOURCE = Path(__file__).resolve().parents[1] / ("windows/backend" if sys.platform=="win32" else "src")

def model(path, multiplier):
    book = Workbook()
    sheet = book.active
    sheet.title = "Main"
    for row in [
        ["Year", 2025, 2026, 2027], ["Rmb mn"], ["Income Statement"],
        ["On-premise deployment", 10, 12, 15], ["Cloud-based deployment", 7, 9, 11],
        ["Total revenue", 17, 21, 26], ["Cost of revenue", 8, 9, 10],
        ["Gross profit", 9, 12, 16], ["Operating income", 5, 7, 9],
    ]:
        sheet.append([row[0], *[x if row[0]=="Year" else multiplier*x for x in row[1:]]])
    book.save(path)

from contextlib import contextmanager
import queue
import subprocess
import threading

@contextmanager
def rpc(root):
    env={**os.environ,"RESEARCH_LIBRARY_ROOT":str(root),"PYTHONDONTWRITEBYTECODE":"1","PYTHONUTF8":"1","PYTHONIOENCODING":"utf-8"}
    engine=os.environ.get("TEST_MODEL_ENGINE")
    command=[engine,"server"] if engine else [sys.executable,"-B",str(SOURCE/"server.py")]
    proc=subprocess.Popen(command,env=env,stdin=subprocess.PIPE,stdout=subprocess.PIPE)
    replies=queue.Queue()
    def read():
        for line in proc.stdout:
            replies.put(json.loads(line))
        replies.put(None)
    reader=threading.Thread(target=read,daemon=True)
    reader.start()
    seq=0
    def send(method,params,notify=False):
        nonlocal seq
        seq+=1
        msg={"jsonrpc":"2.0","method":method,"params":params}
        if not notify:msg["id"]=seq
        proc.stdin.write((json.dumps(msg)+"\n").encode("utf-8"));proc.stdin.flush()
        if not notify:
            while True:
                reply=replies.get(timeout=45)
                assert reply is not None,"MCP server exited"
                if reply.get("id")==seq:
                    assert "error" not in reply,reply
                    return reply["result"]
    try:
        send("initialize",{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"model-smoke","version":"1"}})
        send("notifications/initialized",{},True)
        yield send
    finally:
        proc.stdin.close()
        try:proc.wait(timeout=5)
        except subprocess.TimeoutExpired:proc.kill();proc.wait()
        reader.join(timeout=5)
        proc.stdout.close()
        assert proc.returncode==0, f"MCP process exited with {proc.returncode}"

def run(root):
    inbox=root/"inbox"
    data=root/"data"
    inbox.mkdir()
    data.mkdir()
    file=inbox/"Example-GS.xlsx"
    model(file,1)
    model(inbox/"Example-MS.xlsx",2)
    prefs={"source_folders":[str(inbox)],"search_mode":"keyword","auto_scan":False,"app_managed":False}
    settings=data/"settings.json"
    settings.write_text(json.dumps(prefs))
    with rpc(root) as send:
        assert "lookup_model_metric" in {t["name"] for t in send("tools/list",{})["tools"]}
        def call(**changes):
            args={"company_terms":["Example"],"metric":"营业收入","year":2027,**changes}
            response=send("tools/call",{"name":"lookup_model_metric","arguments":args})
            assert not response.get("isError"),response["content"]
            reply=json.loads(response["content"][0]["text"])
            print(reply.get("status"),flush=True)
            return reply
        assert (call())["status"]=="disabled"
        prefs["experimental_model_lookup"]=True
        settings.write_text(json.dumps(prefs))
        matches=call()
        assert matches["status"]=="select_model" and len(matches["documents"])==2, matches
        answer=call(institution="高盛")
        ev=answer["evidence"]
        assert (answer["status"],ev["sheet"],ev["cell"],ev["value"],ev["currency"],ev["scale"])==("matched","Main","D6",26,"CNY",1000000),answer
        branch=call(doc_id=answer["document"]["doc_id"],company_terms=[],metric="云收入")
        assert branch["evidence"]["cell"]=="D5" and branch["evidence"]["value"]==11,branch
        assert (call(institution="高盛",year=2024))["status"]=="no_confirmed_match"
        model(file,5)
        assert (call(institution="高盛"))["status"]=="source_changed_or_missing"
        prefs["experimental_model_lookup"]=False
        settings.write_text(json.dumps(prefs))
        assert (call())["status"]=="disabled"
    print("PASS: MCP startup, default off, live toggle, two banks, total, segment, absent year, stale workbook and disable")

if __name__=="__main__":
    with TemporaryDirectory() as directory:
        run(Path(directory))
