"""URL extraction and limits shared by the Mac app and the command line."""
import importlib.util
import io
import json
import os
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

    def test_direct_urls_share_9000_characters(self):
        body = "<main>" + "가" * 12000 + "</main>"
        for count, per_page in [(1, 9000), (2, 4500), (3, 3000)]:
            urls = [f"https://example.org/{i}" for i in range(count)]
            with self.subTest(count=count), patch.object(reader.urllib.request, "build_opener") as opener:
                opener.return_value.open.side_effect = lambda *args, **kwargs: self.response(body)
                docs = reader.direct_docs(urls, "요약")
                self.assertEqual([len(doc[2]) for doc in docs], [per_page] * count)

    def test_search_excerpts_include_separators_in_limit(self):
        self.assertEqual(len(reader.pick_passages("검색", "가" * 13000)), 3000)
        excerpt = reader.pick_passages("bb", "aa. bb. cc. dd.", limit=10, size=3)
        self.assertIn("bb.", excerpt)
        self.assertLessEqual(len(excerpt), 10)

    def test_token_limit_sent_in_model_request(self):
        for env, expected in [({}, 2000), ({"AGX_MAX_TOKENS": "1000"}, 1000)]:
            with self.subTest(env=env), patch.dict(os.environ, env, clear=True), patch.object(reader.urllib.request, "urlopen") as send:
                send.return_value = io.BytesIO(b"{}")
                reader.ask_llm("질문", [("자료", "https://example.org", "본문")])
                request = send.call_args.args[0]
                self.assertEqual(json.loads(request.data)["max_tokens"], expected)
