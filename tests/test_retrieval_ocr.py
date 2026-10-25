import os,sys,tempfile,unittest
from pathlib import Path
fixture=tempfile.TemporaryDirectory();os.environ['RESEARCH_LIBRARY_ROOT']=fixture.name
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'src'))
from library import Library
from paths import INBOX
from pdf_ocr import image_regions
import pymupdf as pdf
class RetrievalOCR(unittest.TestCase):
 def test_name_and_body(self):
  lib=Library(lambda:{'source_folders':[str(INBOX)],'search_mode':'keyword','top_k':8})
  (INBOX/'Northstar_Research_中英对照访谈.txt').write_text('A sample discussion with Northstar Research about ExampleTopic. UniqueFact42.',encoding='utf8')
  for i in range(12):(INBOX/f'Other{i}_中英对照访谈.txt').write_text('中英对照访谈\nResearch Northstone analyst opinion.',encoding='utf8')
  lib.sync()
  # Reverse metadata enumeration: ordering must not depend on ingestion order.
  original=lib.active_docs
  lib.active_docs=lambda **kw:dict(reversed(list(original(**kw).items())))
  for q in ['Northstar_Research_中英对照访谈','Northstar Research 中英对照访谈.txt','Northstar Research','Northstar']:
   self.assertEqual(lib.search_documents(q)['documents'][0]['file_name'],'Northstar_Research_中英对照访谈.txt')
   self.assertEqual(lib.search(q,mode='keyword')['results'][0]['file_name'],'Northstar_Research_中英对照访谈.txt')
  self.assertEqual(lib.search('UniqueFact42',mode='keyword')['count'],1)
  self.assertEqual(lib.search('AbsentToken999',mode='keyword')['count'],0)
  lib.db.close()
 def test_scans_background_and_mixed_page(self):
  img=pdf.Pixmap(pdf.csRGB,pdf.IRect(0,0,300,300),False);img.clear_with(240);raw=img.tobytes('png')
  doc=pdf.open();p=doc.new_page(width=600,height=800);p.insert_image(p.rect,stream=raw)
  self.assertEqual(len(image_regions(p,'')),1)
  for y in [100,300,500,700]:p.insert_text((30,y),'Existing text layer with enough readable words to avoid duplicated recognition of decorative background.',fontsize=10)
  self.assertEqual(image_regions(p,p.get_text()),[])
  p.insert_image(pdf.Rect(320,350,570,470),stream=raw)
  result=image_regions(p,p.get_text());self.assertEqual(len(result),1);self.assertLess(result[0].get_area(),p.rect.get_area()/2)
  doc.close()
if __name__=='__main__':unittest.main()
