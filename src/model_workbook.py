"""Open saved cell values without running Office or recalculating formulas."""
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path
from openpyxl.utils import get_column_letter
from openpyxl.cell.read_only import EMPTY_CELL
from excel_compat import open_compatible_books

OLE = bytes.fromhex('d0cf11e0a1b11ae1')

@dataclass(slots=True)
class LegacyCell:
    row: int
    column: int
    value: object
    number_format: str
    data_type: str

    @property
    def coordinate(self):
        return f'{get_column_letter(self.column)}{self.row}'

class LegacySheet:
    def __init__(self, book, sheet):
        self.book = book
        self.sheet = sheet
        self.title = sheet.name
        self.sheet_state = 'hidden' if sheet.visibility else 'visible'

    def iter_rows(self, max_row, max_col):
        import xlrd
        for i in range(min(max_row, self.sheet.nrows)):
            row = []
            for j in range(min(max_col, self.sheet.row_len(i))):
                source = self.sheet.cell(i, j)
                value = source.value
                if source.ctype in (xlrd.XL_CELL_EMPTY, xlrd.XL_CELL_BLANK):
                    row.append(EMPTY_CELL)
                    continue
                kind = 'n'
                if source.ctype == xlrd.XL_CELL_DATE:
                    value = xlrd.xldate_as_datetime(value, self.book.datemode)
                elif source.ctype == xlrd.XL_CELL_ERROR:
                    kind, value = 'e', xlrd.error_text_from_code.get(value, '#ERROR!')
                elif source.ctype == xlrd.XL_CELL_BOOLEAN:
                    value = bool(value)
                elif source.ctype == xlrd.XL_CELL_TEXT:
                    kind = 's'
                elif isinstance(value,float) and value.is_integer():
                    value = int(value)
                fmt = self.book.format_map.get(self.book.xf_list[source.xf_index].format_key)
                row.append(LegacyCell(i+1, j+1, value, fmt.format_str if fmt else 'General', kind))
            yield row

@contextmanager
def sheet_pairs(path):
    with Path(path).open('rb') as stream:
        legacy = stream.read(8) == OLE
    if legacy:
        import xlrd
        book = xlrd.open_workbook(path, formatting_info=True, on_demand=True, ragged_rows=True)
        def sheets():
            for name in book.sheet_names():
                try:
                    yield LegacySheet(book,book.sheet_by_name(name)),None
                finally:
                    book.unload_sheet(name)
        try:
            yield sheets()
        finally:
            book.release_resources()
    else:
        formulas, values, _ = open_compatible_books(path)
        try:
            yield ((s, formulas[s.title]) for s in values)
        finally:
            for book in (formulas,values):
                book.close()
                book._research_stream.close()
