#!/usr/bin/env python3
# agx 검색·요약 시험 — Python 3.8 표준 라이브러리만 사용.
# 흐름: 검색(DuckDuckGo HTML, 실패 시 위키백과 API) -> 상위 페이지 본문 가져오기 -> llama-server로 출처 달린 요약.
# 봇 검증(403/챌린지)을 받은 페이지는 우회하지 않고 건너뛴다.
import sys, json, re, time, html, urllib.parse, urllib.request

UA = "agx-search-test/0.1 (personal test; urllib)"
LLM = "http://127.0.0.1:8080/v1/chat/completions"
MAX_PAGES = 3
CHARS_PER_PAGE = 3000


def get(url, timeout=15):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept-Language": "ko,en;q=0.8"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        raw = r.read(2_000_000)
        cs = r.headers.get_content_charset() or "utf-8"
        return r.status, raw.decode(cs, "replace")


def looks_challenged(text):
    t = text[:20000].lower()
    return ("just a moment" in t and "challenge" in t) or "cf-chl" in t or "anomaly-modal" in t


def search_ddg(q):
    st, body = get("https://html.duckduckgo.com/html/?" + urllib.parse.urlencode({"q": q}))
    if looks_challenged(body):
        raise RuntimeError("ddg challenge")
    out = []
    for m in re.finditer(r'class="result__a"[^>]*href="([^"]+)"[^>]*>(.*?)</a>', body, re.S):
        href = html.unescape(m.group(1))
        if "uddg=" in href:
            href = urllib.parse.unquote(urllib.parse.parse_qs(urllib.parse.urlparse(href).query)["uddg"][0])
        if "duckduckgo.com/y.js" in href:  # 광고
            continue
        out.append((re.sub("<.*?>", "", html.unescape(m.group(2))).strip(), href))
    if not out:
        raise RuntimeError("ddg no results")
    return out


def search_wiki(q, lang="ko"):
    st, body = get(f"https://{lang}.wikipedia.org/w/api.php?" + urllib.parse.urlencode(
        {"action": "query", "list": "search", "srsearch": q, "format": "json", "srlimit": 5}))
    hits = json.loads(body)["query"]["search"]
    return [(h["title"], f"https://{lang}.wikipedia.org/wiki/" + urllib.parse.quote(h["title"].replace(" ", "_"))) for h in hits]


def wiki_extract(url):
    host = urllib.parse.urlparse(url).netloc
    title = urllib.parse.unquote(url.split("/wiki/", 1)[1])
    st, body = get(f"https://{host}/w/api.php?" + urllib.parse.urlencode(
        {"action": "query", "prop": "extracts", "explaintext": 1, "titles": title, "format": "json", "redirects": 1}))
    pages = json.loads(body)["query"]["pages"]
    return re.sub(r"\s+", " ", next(iter(pages.values())).get("extract", "")).strip()


def page_text(body):
    body = re.sub(r"(?is)<(script|style|noscript|nav|header|footer|svg)[^>]*>.*?</\1>", " ", body)
    body = re.sub(r"(?s)<[^>]+>", " ", body)
    body = html.unescape(body)
    return re.sub(r"\s+", " ", body).strip()


def ask_llm(question, docs):
    ctx = "\n\n".join(f"[{i+1}] {t}\nURL: {u}\n{txt}" for i, (t, u, txt) in enumerate(docs))
    msgs = [
        {"role": "system", "content": "너는 검색 결과를 요약하는 조수다. 주어진 자료에 있는 내용만 쓰고, 문장마다 근거 자료 번호를 [1]처럼 단다. 자료에 없으면 없다고 말한다. 한국어로 답한다."},
        {"role": "user", "content": f"질문: {question}\n\n자료:\n{ctx}\n\n위 자료로 질문에 답하는 요약을 5문장 안팎으로 써라. /no_think"},
    ]
    req = urllib.request.Request(LLM, data=json.dumps({"messages": msgs, "temperature": 0.3, "max_tokens": 700, "cache_prompt": False}).encode(),
                                 headers={"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=1800) as r:
        res = json.load(r)
    return res, time.time() - t0


def main():
    question = sys.argv[1]
    query = sys.argv[2] if len(sys.argv) > 2 else question
    print(f"# 질문: {question}\n# 검색어: {query}")
    try:
        results, engine = search_ddg(query), "duckduckgo"
    except Exception as e:
        print(f"# DuckDuckGo 실패({e}) -> 위키백과 검색")
        results, engine = search_wiki(query), "wikipedia"
    print(f"# 검색 엔진: {engine}, 결과 {len(results)}건")
    docs = []
    for title, url in results:
        if len(docs) >= MAX_PAGES:
            break
        try:
            if ".wikipedia.org/wiki/" in url:
                docs.append((title, url, wiki_extract(url)[:CHARS_PER_PAGE]))
                print(f"  사용: {url} ({len(docs[-1][2])}자, 위키백과 API 본문)")
                continue
            st, body = get(url)
            if looks_challenged(body):
                print(f"  건너뜀(봇 검증): {url}")
                continue
            txt = page_text(body)[:CHARS_PER_PAGE]
            if len(txt) < 300:
                print(f"  건너뜀(본문 짧음 {len(txt)}자): {url}")
                continue
            docs.append((title, url, txt))
            print(f"  사용: {url} ({len(txt)}자)")
        except Exception as e:
            print(f"  건너뜀({type(e).__name__}: {e}): {url}")
    if not docs:
        print("# 사용할 문서 없음"); return
    res, dt = ask_llm(question, docs)
    tm = res.get("timings", {})
    print("\n## 요약\n" + res["choices"][0]["message"]["content"].strip())
    print("\n## 출처")
    for i, (t, u, _) in enumerate(docs):
        print(f"[{i+1}] {t} — {u}")
    print(f"\n# 시간 {dt:.1f}초 | 프롬프트 {tm.get('prompt_n')}토큰 {tm.get('prompt_per_second', 0):.1f}tok/s | "
          f"생성 {tm.get('predicted_n')}토큰 {tm.get('predicted_per_second', 0):.2f}tok/s")


if __name__ == "__main__":
    main()
