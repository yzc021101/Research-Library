"""Regression checks for saved-value reconciliation and annual captions."""
from pathlib import Path
import sys
import unittest
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / ('windows/backend' if sys.platform=='win32' else 'src')))
from formula_units import fill_units, operands
from model_lookup import period
from sheet_context import additive_amount, revenue_mix_columns


class UnitTest(unittest.TestCase):
    def test_formula_subset(self):
        self.assertEqual(operands("=SUM('Driver''s'!B1:B2)",'Main'), (("driver's",'B1'),("driver's",'B2')))
        for formula in ('=B1*1000','=B1/B2','=SUM(B1:B100)','=AVERAGE(B1:B2)'):
            self.assertEqual(operands(formula,'Main'),())

    def test_reconciliation_and_competing_units(self):
        def hit(sheet, cell, currency=None, scale=None):
            return dict(sheet=sheet,cell=cell,currency=currency,scale=scale,unit_cell='A1',corroboration_only=False)
        for amount,second,expect in [(100,None,'USD'),(101,None,None),(100,'CNY',None)]:
            with self.subTest(amount=amount,second=second):
                child=hit('Driver','C3')
                source=hit('Main','B2','USD',10**6)
                refs=(('driver','C3'),('driver','C4'))
                graph={('main','B2'):(amount,refs),('driver','C3'):(40,()),('driver','C4'):(60,())}
                hits=[source,child]
                if second:
                    hits.append(hit('Other','B2',second,10**6))
                    graph['other','B2']=(amount,refs)
                fill_units({'test':hits},graph)
                self.assertEqual(child['currency'],expect)

    def test_mix_table_amount(self):
        from openpyxl import Workbook
        sheet=Workbook().active
        sheet.append(['Revenue mix by Application','1Q26E','2Q26E','3Q26E','4Q26E','2026E'])
        sheet.append(['Example',10,15,30,20,75])
        quarters=revenue_mix_columns(sheet['A1'].value,sheet[1],2026)
        self.assertTrue(additive_amount('=SUM(B2:E2)',sheet['F2'],sheet[2],quarters))
        for expr in ('=B2/E2','=SUM(B2:D2)','=B2+C2+D2+E2-1'):
            self.assertFalse(additive_amount(expr,sheet['F2'],sheet[2],quarters))
        sheet['C2'].number_format='0%'
        self.assertFalse(additive_amount('=SUM(B2:E2)',sheet['F2'],sheet[2],quarters))
        self.assertEqual(revenue_mix_columns('Production mix',sheet[1],2026),{})

    def test_annual_caption(self):
        for label,expect in [('2024年报',2024),('2024 中报',None),('2024年半年度报告',None),('2024Q4',None)]:
            with self.subTest(label=label):
                self.assertEqual(period(SimpleNamespace(value=label,number_format='General')),expect)

if __name__=='__main__':
    unittest.main()
