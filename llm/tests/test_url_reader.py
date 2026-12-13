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

    def test_linked_summary_skips_failed_and_duplicate_articles(self):
        root = "https://example.org/"
        links = [{"url": root + name, "title": name} for name in ["copy", "missing", "chapter"]]
        landing = {"url": root, "title": "목차", "text": "본문 목차", "links": links}
        def visit(seed, flag, url):
            self.assertEqual((seed, flag), (root, "--visit"))
            if url.endswith("missing"):
                raise ValueError("404")
            text = landing["text"] if url.endswith("copy") else "가" * 12000
            return {"url": url, "title": "목차", "text": text}
        with patch.object(reader, "read_document", return_value=landing), patch.object(reader, "renderer_result", side_effect=visit):
            docs, count = reader.site_docs([root], "요약", lambda *args: None)
        self.assertEqual(count, 1)
        self.assertEqual([doc[0] for doc in docs], ["목차", "chapter"])
        self.assertEqual(sum(len(text) for _, _, text in docs), 9000)

    def test_four_child_limit_is_shared_across_roots(self):
        roots = ["https://example.org/", "https://example.net/"]
        def discover(url, discover):
            self.assertTrue(discover)
            return {"url": url, "title": url, "text": url, "links": [
                {"url": url + str(i), "title": str(i)} for i in range(6)]}
        def visit(seed, flag, url):
            return {"url": url, "title": url, "text": url * 800}
        with patch.object(reader, "read_document", side_effect=discover), patch.object(reader, "renderer_result", side_effect=visit):
            docs, count = reader.site_docs(roots, "요약", lambda *args: None)
        self.assertEqual(count, 4)
        for root in roots:
            pages = [text for _, url, text in docs if url.startswith(root)]
            self.assertEqual(len(pages), 3)
            self.assertLessEqual(sum(map(len, pages)), 4500)
