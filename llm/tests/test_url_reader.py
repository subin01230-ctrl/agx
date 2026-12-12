"""Regression coverage for a JavaScript archive whose initial <main> is empty."""
import importlib.util
import io
import unittest
from email.message import Message
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("agx_search", Path(__file__).resolve().parents[1] / "agx-search.py")
reader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reader)


class URLReaderTests(unittest.TestCase):
    def response(self, body):
        response = io.BytesIO(body.encode())
        response.headers = Message()
        response.headers["Content-Type"] = "text/html; charset=utf-8"
        response.geturl = lambda: "https://example.org/"
        return response

    def test_script_fills_empty_main(self):
        url = "https://example.org/#/world"
        page = '<head><title>설정집</title><script src="app.js"></script></head><header>메뉴</header><main></main>'
        with patch.object(reader.urllib.request, "build_opener") as opener, patch.object(reader, "rendered_page") as render:
            opener.return_value.open.return_value = self.response(page)
            render.return_value = ("설정집", url, "봉인력 102년의 기록")
            self.assertEqual(reader.read_link(url, "세계관"), render.return_value)
            render.assert_called_once_with(url)

    def test_article_with_script_already_contains_text(self):
        url = "https://example.org/"
        page = '<title>설정집</title><script src="stats.js"></script><main>국가와 마을</main>'
        with patch.object(reader.urllib.request, "build_opener") as opener, patch.object(reader, "rendered_page") as render:
            opener.return_value.open.return_value = self.response(page)
            self.assertEqual(reader.read_link(url, "세계관"), ("설정집", url, "국가와 마을"))
            render.assert_not_called()
