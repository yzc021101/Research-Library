"""Shared UI catalog and language-independent protocol invariants."""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
CATALOG = json.loads((ROOT / 'assets/InterfaceMessages.json').read_text(encoding='utf8'))


class InterfaceLanguageTests(unittest.TestCase):
    def test_component_catalogs_have_translations(self):
        for path in (ROOT / 'packaging').glob('components-*.json'):
            data = json.loads(path.read_text(encoding='utf8'))
            for value in re.findall(r'"(?:description|name)"\s*:\s*"([^"]+)"', json.dumps(data, ensure_ascii=False)):
                if re.search('[一-鿿]', value):
                    self.assertIn(value, CATALOG['messages'])

    def test_location_rules_preserve_names_and_positions(self):
        examples = {'PDF 第 35 页': 'PDF page 35', '幻灯片 2 · 图片 3': 'Slide 2 · Image 3',
                    '收入预测 · 行 7–12': '收入预测 · Rows 7–12', '正文块 3–6 · 结论': 'Text blocks 3–6 · 结论'}
        for raw, expected in examples.items():
            result = raw
            for pattern, replace in CATALOG['locations'].items():
                result = re.sub(pattern, replace.replace('$1', r'\g<1>'), result)
            self.assertEqual(expected, result)

    def test_translations_are_nonempty_and_english(self):
        for values in CATALOG.values():
            for key, value in values.items():
                self.assertTrue(value.strip(), key)
                self.assertNotRegex(value, '[一-鿿]')

    def test_localization_resources_are_packaged(self):
        for file in ('native/build.sh','windows/frontend/ResearchLibrary.Windows.csproj'):
            self.assertIn('InterfaceMessages.json', (ROOT / file).read_text(encoding='utf8'))
        for lang in ('en', 'zh-Hans'):
            text=(ROOT / 'native' / (lang+'.lproj') / 'InfoPlist.strings').read_text(encoding='utf8')
            self.assertIn('CFBundleDisplayName', text)
            self.assertEqual(text.count('FolderUsageDescription'), 3)


if __name__ == '__main__':
    unittest.main()
