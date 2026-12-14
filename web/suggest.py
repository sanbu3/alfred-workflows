from concurrent.futures import ThreadPoolExecutor
import json
import os
import re
import sys
from urllib.parse import urlencode, quote
from urllib.request import Request, urlopen


ENGINES = {
    "google": (
        "Google", "https://www.google.com/search", "q",
        "https://suggestqueries.google.com/complete/search", "q",
        {"output": "chrome", "ie": "utf8", "oe": "utf8", "hl": "zh-CN"},
    ),
    "bing": (
        "Bing", "https://www.bing.com/search", "q",
        "https://www.bing.com/osjson.aspx", "query",
        {"language": "zh-CN", "market": "zh-CN", "FORM": "OSJSON"},
    ),
    "bd": (
        "百度", "https://www.baidu.com/s", "wd",
        "https://suggestion.baidu.com/su", "wd",
        {"action": "opensearch", "ie": "utf-8"},
    ),
    "ddg": (
        "DuckDuckGo", "https://duckduckgo.com/", "q",
        "https://duckduckgo.com/ac/", "q",
        {"type": "list"},
    ),
}
DEFAULT_ENGINES = ("google", "bing")
HEADERS = {
    "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
    "User-Agent": (
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    ),
}


def build_url(base, params):
    return base + "?" + urlencode(params, quote_via=quote)


def get_suggestions(engine, query):
    _, _, _, endpoint, query_key, params = ENGINES[engine]
    request = Request(build_url(endpoint, dict(params, **{query_key: query})), headers=HEADERS)
    try:
        with urlopen(request, timeout=1.7) as response:
            payload = json.loads(response.read(65536))
        suggestions = payload[1]
    except (OSError, ValueError, TypeError, LookupError):
        return []
    if not isinstance(suggestions, list):
        return []

    seen = {query.casefold()}
    result = []
    for suggestion in suggestions:
        if not isinstance(suggestion, str):
            continue
        term = " ".join(suggestion.split())
        if term and term.casefold() not in seen:
            seen.add(term.casefold())
            result.append(term)
    return result


def search_item(engine, term, *, is_suggestion=False, prefix=""):
    name, search_url, query_key, _, _, _ = ENGINES[engine]
    return {
        "uid": f"{engine}:{term}",
        "title": term,
        "subtitle": f"{name} · " + ("联想" if is_suggestion else "搜索原词"),
        "arg": build_url(search_url, {query_key: term}),
        "autocomplete": prefix + term,
        "icon": {"path": f"{engine}.png"},
    }


def results(raw_query, completed_query):
    match = re.match(r"^(google|bing|bd|ddg)\s+", raw_query.lstrip(), flags=re.IGNORECASE)
    prefix = match.group(1).lower() + " " if match else ""
    query = raw_query.lstrip()[match.end():].strip() if match else raw_query.strip()
    engines = (match.group(1).lower(),) if match else DEFAULT_ENGINES

    if not query:
        title = f"用 {ENGINES[engines[0]][0]} 搜索" if prefix else "输入搜索词"
        return {"items": [{
            "title": title,
            "subtitle": "Google 和 Bing · bd 百度 · ddg DuckDuckGo" if not prefix else "输入关键词查看联想",
            "valid": False,
        }]}

    items = [search_item(engine, query, prefix=prefix) for engine in engines]
    output = {"items": items, "skipknowledge": True}
    if prefix + query != completed_query:
        output["rerun"] = 0.15
        output["variables"] = {"suggest_query": prefix + query}
        return output

    with ThreadPoolExecutor(max_workers=len(engines)) as executor:
        futures = {engine: executor.submit(get_suggestions, engine, query) for engine in engines}
        suggestions = {engine: job.result() for engine, job in futures.items()}
    for rank in range(8 if prefix else 4):
        for engine in engines:
            if rank < len(suggestions[engine]):
                items.append(search_item(engine, suggestions[engine][rank], is_suggestion=True, prefix=prefix))
    return output


if __name__ == "__main__":
    raw_query = sys.argv[1] if len(sys.argv) > 1 else ""
    print(json.dumps(results(raw_query, os.environ.get("suggest_query")), ensure_ascii=True))
