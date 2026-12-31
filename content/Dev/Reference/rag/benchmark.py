#!/usr/bin/env python3
"""Retrieval benchmark for the Survival on a Stick offline docs index (two query sets).

`lexical` (14 queries): every target was verified to contain the query's words
somewhere in its text (or, for 'sourdough'/'99 percent', to be the on-topic
document the query names), so it measures exact/lexical recall.

`paraphrase` (10 queries): the question is written in different vocabulary from the
answer document, so BM25 cannot match it on most terms (each target shares at most
two query terms and several share none).  This is the regression set the PR 2
hybrid/vector search has to beat; `--verify-paraphrase` prints the shared terms per
target.

Both sets run against a scratch benchmark database that carries the `u61_bench`
(unicode61) and `porter_bench` (porter unicode61) FTS5 tables built with --make-bench;
each bench row's rowid is the real `chunks.chunk_id`, so the vector sidecar ids line up.

With --vectors (or --source-index) the lexical tables are joined by two PR 2 rows:
`vector_only` (float16 sidecar cosine) and `hybrid_rrf` (Reciprocal Rank Fusion,
k = 60, over the porter AND top-50 and vector top-50).  Query embedding uses the shared
CPU llama-server --embeddings started on demand and stopped at exit.

Usage:
    python benchmark.py --index D:\\Dev\\Reference\\rag\\docs-index.sqlite --make-bench --bench C:\\rag-bench\\bench.sqlite
    python benchmark.py --index C:\\rag-bench\\bench.sqlite
    python benchmark.py --index C:\\rag-bench\\bench.sqlite --set paraphrase --verify-paraphrase
    python benchmark.py --index C:\\rag-bench\\bench.sqlite --vectors D:\\Dev\\Reference\\rag\\docs-vectors.bin --drive D:\\
"""
from __future__ import annotations

import argparse
import re
import sqlite3
import sys
from pathlib import Path

RAG_DIR = Path(__file__).resolve().parent
if str(RAG_DIR) not in sys.path:
    sys.path.insert(0, str(RAG_DIR))

import docsindex  # noqa: E402
import vectors  # noqa: E402

QUERIES = [
    {"q": "how to disinfect water with chlorine",
     "why": "Water-Treatment.html and three zimgit-water PDFs contain all three terms",
     "targets": ["FieldOps/Water-Treatment.html",
                 "zimgit-water_en_2024-08.zim::files/Water (5).pdf",
                 "zimgit-water_en_2024-08.zim::files/Water (6).pdf",
                 "zimgit-water_en_2024-08.zim::files/Water (7).pdf"]},
    {"q": "treating water in the wilderness",
     "why": "Water-Treatment.html has no 'treating' or 'wilderness'; the wilderness books do",
     "targets": ["Pathfinder Wilderness First Aid", "Wilderness and Survival Medicin",
                 "Survivor Kid", "The wilderness survival guide"]},
    {"q": "emp protection faraday cage",
     "why": "the EMP pack PDFs and EMP-Protection.html contain all four terms",
     "targets": ["FieldOps/EMP/cisa-emp-protection-resilience-guidelines-2019.pdf",
                 "FieldOps/EMP/EMP-Protection.html",
                 "FieldOps/EMP/emp-commission-report"]},
    {"q": "emergency phrases Spanish pronunciation",
     "why": "only EmergencyPhrases.html has all four terms",
     "targets": ["Docs/EmergencyPhrases.html"]},
    {"q": "first aid burn treatment",
     "why": "FirstAidCards.html and the First Aid and Medicine PDFs contain all four terms",
     "targets": ["Docs/FirstAidCards.html", "First Aid and Medicine",
                 "Living Ready Pocket Manual"]},
    {"q": "wire gauge amperage",
     "why": "no Power guide has 'amperage'; five books contain all three terms",
     "targets": ["Energy Independence for All the", "I Plan to Survive",
                 "How to Build Animal Housing", "Backwoods Home Magazine #100",
                 "Private Power Plan"]},
    {"q": "solar panel battery sizing",
     "why": "Power-Reference.html has all four terms; the Solar Electricity books lead the books",
     "targets": ["Power/Power-Reference.html", "Power/README.html",
                 "Solar Electricity Handbook", "Living Off the Grid", "Bugging In",
                 "Backwoods Home Magazine #140"]},
    {"q": "obd-ii diagnostic code",
     "why": "Mobility/OBD-II-Codes.html and Mobility/README.html contain all four terms",
     "targets": ["Mobility/OBD-II-Codes.html", "Mobility/README.html"]},
    {"q": "sourdough starter rye flour",
     "why": "no chunk has all four terms; Prep School book is the sourdough title plus doc-level all-term docs",
     "targets": ["Prep School_ Homemade Yeast & Sourdough", "Prepping a to Z",
                 "Storey's Basic Country Skills", "Economic Food Storage Strategies",
                 "A Mushroom Is a Misunderstood", "Kitchen Sink Farming",
                 "Living Off the Grid", "Food Preparation (5).pdf"]},
    {"q": "rabbit field dressing belly",
     "why": "Airgun Fieldcraft and The Hunter's Guide to Butchering contain all four terms",
     "targets": ["Airgun Fieldcraft", "The Hunter's Guide to Butcherin",
                 "Basic Butchering of Livestock", "52 Deer Hunting Tips"]},
    {"q": "brazing aluminum repair",
     "why": "no Bench guide has 'brazing'/'aluminum'; the gunsmithing books do",
     "targets": ["The Gunsmith Guide", "The Gunsmith_ A Practical Guide",
                 "Gunsmithing - the AR-15", "The Gun Digest Book",
                 "Bladesmithing With Murray Carter"]},
    {"q": "ham antenna length calculator",
     "why": "Comms/README.html has all four terms; Antenna-Calculator.html has three",
     "targets": ["Comms/README.html", "Comms/Antenna-Calculator.html",
                 "Antenna Basics", "Antenna Anthology"]},
    {"q": "canning low acid food pressure canner",
     "why": "the USDA and food-preparation PDFs contain all six terms",
     "targets": ["usda-2015_en_2025-04.zim::files/GUIDE",
                 "zimgit-food-preparation_en_2025-04.zim::files/Food Preparation (10).pdf",
                 "Food Preparation (14).pdf", "Canning and Preserving Book", "Canology"]},
    {"q": "99 percent rubbing alcohol disinfect",
     "why": "no chunk has all five terms; the zimgit-medicine First Aid PDFs contain all five in-document",
     "targets": ["First Aid and Medicine", "Kiwix/zimgit-medicine"]},
]

# Paraphrase set: the answer document does not contain the question's vocabulary (each
# target below shares at most one or two query terms, and several share none), so the
# lexical builders score poorly by construction.  PR 2's hybrid search must beat the
# lexical rows here; `--verify-paraphrase` prints the shared terms per target.
#
# `alternates` are pre-declared accepted sources (other guides, PDFs or books that also
# answer the question).  They were listed before any hybrid evaluation so that a valid
# result from the larger corpus is not scored as a miss; both the strict (targets only)
# and accepted (targets + alternates) ranks are reported.
_ALT_FIRST_AID = ["FieldOps/FieldOps-Reference.html",
                  "First Aid and Medicine",
                  "Pathfinder Wilderness First Aid",
                  "The Survival Medicine Handbook",
                  "Wilderness and Survival Medicin",
                  "Living Ready Pocket Manual"]
_ALT_WATER = ["How to Purify Water",
              "zimgit-water_en_2024-08.zim::files/Water",
              "A Prepper's Guide to Rainwater",
              "FieldOps/FieldOps-Reference.html"]

PARAPHRASE_QUERIES = [
    {"q": "swallowed something toxic",
     "why": "FirstAidCards poisoning section; no query term occurs in the document",
     "targets": ["Docs/FirstAidCards.html"],
     "alternates": _ALT_FIRST_AID},
    {"q": "something stuck in their throat",
     "why": "FirstAidCards choking section; only 'throat' occurs in the document",
     "targets": ["Docs/FirstAidCards.html"],
     "alternates": _ALT_FIRST_AID},
    {"q": "sanitizing muddy creek water",
     "why": "Water-Treatment.html; only 'water' occurs in the document",
     "targets": ["FieldOps/Water-Treatment.html"],
     "alternates": _ALT_WATER},
    {"q": "filtering river sludge through cloth",
     "why": "Water-Treatment.html pre-treatment section; only 'filtering'/'cloth' occur",
     "targets": ["FieldOps/Water-Treatment.html"],
     "alternates": _ALT_WATER},
    {"q": "how thick a wire for twenty amp circuit",
     "why": "Circuit-Calc.html wire-gauge section; only 'wire' occurs in the document",
     "targets": ["Power/Circuit-Calc.html"],
     "alternates": ["Power/Power-Reference.html",
                    "Power/README.html",
                    "Solar Electricity Handbook"]},
    {"q": "blinking check engine warning lamp",
     "why": "OBD-II-Codes.html; only 'check'/'engine' occur in the document",
     "targets": ["Mobility/OBD-II-Codes.html"],
     "alternates": ["Mobility/Mobility-Reference.html",
                    "Mobility/README.html"]},
    {"q": "stop a frozen application",
     "why": "Stop-Process.md and taskkill.md; only 'stop' occurs, neither talks about a frozen app",
     "targets": ["Dev/Reference/PowerShell-docs/reference/7.7/Microsoft.PowerShell.Management/Stop-Process.md",
                 "Dev/Reference/tldr/windows/taskkill.md"],
     "alternates": ["Dev/Reference/tldr/windows/tasklist.md",
                    "Dev/Reference/tldr/common/kill.md",
                    "Dev/Reference/PowerShell-docs/reference/7.7/Microsoft.PowerShell.Management/Get-Process.md"]},
    {"q": "watch a log file update live",
     "why": "tldr tail.md (follow mode); only 'file' occurs in the page",
     "targets": ["Dev/Reference/tldr/common/tail.md"],
     "alternates": ["Dev/Reference/PowerShell-docs/reference/7.7/Microsoft.PowerShell.Management/Get-Content.md",
                    "Dev/Reference/tldr/windows/get-content.md",
                    "Dev/Reference/tldr/common/less.md"]},
    {"q": "make a new folder including missing parents",
     "why": "tldr mkdir.md; only 'parents' occurs in the page",
     "targets": ["Dev/Reference/tldr/common/mkdir.md"],
     "alternates": ["Dev/Reference/PowerShell-docs/reference/7.7/Microsoft.PowerShell.Management/New-Item.md",
                    "Dev/Reference/tldr/windows/new-item.md",
                    "Dev/Reference/tldr/windows/mkdir.md",
                    "Dev/Reference/Python-Doc/library/os.rst"]},
    {"q": "what is taking up room on my hard drive",
     "why": "tldr du.md; only 'taking' occurs in the page",
     "targets": ["Dev/Reference/tldr/common/du.md"],
     "alternates": ["Dev/Reference/tldr/common/df.md",
                    "Dev/Reference/PowerShell-docs/reference/7.7/Microsoft.PowerShell.Management/Get-ChildItem.md",
                    "Dev/Reference/tldr/windows/get-childitem.md"]},
]

QUERY_SETS = {"lexical": QUERIES, "paraphrase": PARAPHRASE_QUERIES}


def raw_tokens(query):
    tokens = [t for t in re.findall(r"[A-Za-z0-9_]+", (query or "").lower()) if len(t) >= 2]
    out = []
    for t in tokens:
        if t not in out:
            out.append(t)
    return out[:docsindex.MAX_QUERY_TERMS]


def match_string(terms, mode):
    return docsindex.build_match(terms, mode)


def _query(connection, table, match, limit=200):
    if not match:
        return []
    try:
        return connection.execute(
            "SELECT rowid, rel_path FROM %s WHERE %s MATCH ? ORDER BY bm25(%s) LIMIT ?" % (table, table, table),
            (match, int(limit)),
        ).fetchall()
    except sqlite3.OperationalError:
        return []


def distinct_docs(rows, limit=10):
    out = []
    for _rowid, rel in rows:
        if rel not in out:
            out.append(rel)
        if len(out) >= limit:
            break
    return out


def _chunk_paths(connection, chunk_ids):
    """Map bench rowids (= chunks.chunk_id) to rel_path."""
    ids = [int(cid) for cid in chunk_ids]
    if not ids:
        return {}
    placeholders = ",".join("?" for _ in ids)
    rows = connection.execute(
        "SELECT rowid, rel_path FROM porter_bench WHERE rowid IN (%s)" % placeholders, ids
    ).fetchall()
    return {int(rowid): rel for rowid, rel in rows}


def _first_per_doc(rows):
    """Keep the first (best-ranked) row per document path."""
    seen = set()
    out = []
    for chunk_id, rel in rows:
        if rel in seen:
            continue
        seen.add(rel)
        out.append((chunk_id, rel))
    return out


def _lexical_candidate_rows(connection, query, candidates, mode="auto"):
    """Top-`candidates` porter rows as [(chunk_id, rel_path)].

    mode="auto" is the shipped lexical builder (AND then OR backfill); mode="and" is
    the high-precision AND-only list that hybrid_rrf fuses with the vector list.
    """
    terms = docsindex.query_terms(query)
    and_rows = _query(connection, "porter_bench", match_string(terms, "and"), candidates)
    rows = []
    seen = set()
    for row in and_rows:
        if row[0] in seen:
            continue
        seen.add(row[0])
        rows.append((int(row[0]), row[1]))
    if mode == "and":
        return rows[:candidates]
    or_rows = _query(connection, "porter_bench", match_string(terms, "or"), candidates)
    for row in or_rows:
        if row[0] in seen:
            continue
        seen.add(row[0])
        rows.append((int(row[0]), row[1]))
        if len(rows) >= candidates:
            break
    return rows[:candidates]


def vector_rankings(connection, sidecar, embed_fn, query, k=None, candidates=None):
    """Return (vector_rows, hybrid_rows) as [(chunk_id, rel_path)] for one query.

    vector_rows: top-`candidates` chunks by cosine.  hybrid_rows: RRF Fusion over the
    document-level keyword top-`candidates` (porter AND matches only, matching
    docsindex.search_ex) and the document-level vector top-`candidates` with constant
    k (default docsindex.RRF_K = 60).
    """
    k = docsindex.RRF_K if k is None else int(k)
    candidates = docsindex.HYBRID_CANDIDATES if candidates is None else int(candidates)
    query_vector = embed_fn(vectors.query_text(query))
    vector_hits = vectors.vector_search(query_vector, sidecar, limit=candidates)
    paths = _chunk_paths(connection, [chunk_id for chunk_id, _score in vector_hits])
    vector_rows = [(int(chunk_id), paths[int(chunk_id)])
                   for chunk_id, _score in vector_hits if int(chunk_id) in paths]

    lexical_rows = _first_per_doc(
        _lexical_candidate_rows(connection, query, candidates, mode="and"))[:candidates]
    ranked_vector_rows = _first_per_doc(vector_rows)[:candidates]
    # RRF over document-level lists (one vote per document per list), matching
    # docsindex.search_ex: chunk-level votes let a many-chunk book collect several
    # 1/(k + rank) terms and outrank a one-chunk guide.
    lexical_rank = {rel: pos for pos, (_cid, rel) in enumerate(lexical_rows, start=1)}
    vector_rank = {rel: pos for pos, (_cid, rel) in enumerate(ranked_vector_rows, start=1)}
    scores = {}
    for rel, pos in lexical_rank.items():
        scores[rel] = scores.get(rel, 0.0) + 1.0 / (k + pos)
    for rel, pos in vector_rank.items():
        scores[rel] = scores.get(rel, 0.0) + 1.0 / (k + pos)
    id_by_path = {rel: chunk_id for chunk_id, rel in ranked_vector_rows}
    id_by_path.update({rel: chunk_id for chunk_id, rel in lexical_rows})
    big = 10 ** 9
    order = sorted(scores, key=lambda rel: (
        -scores[rel], lexical_rank.get(rel, big), vector_rank.get(rel, big), rel))
    hybrid_rows = [(id_by_path[rel], rel) for rel in order]
    return vector_rows, hybrid_rows


def make_vector_engine(sidecar, embed_fn, connection):
    """Adapter that lazily computes (vector_rows, hybrid_rows) per query."""
    cache = {}

    def rankings(query):
        if query not in cache:
            cache[query] = vector_rankings(connection, sidecar, embed_fn, query)
        return cache[query]

    return rankings


def builders(connection, vector_engine=None):
    def u61_or_all(query):
        return distinct_docs(_query(connection, "u61_bench", match_string(raw_tokens(query), "or")))

    def u61_or_stop(word):
        return distinct_docs(_query(connection, "u61_bench", match_string(docsindex.query_terms(word), "or")))

    def porter_or_stop(word):
        return distinct_docs(_query(connection, "porter_bench", match_string(docsindex.query_terms(word), "or")))

    def porter_and_only(word):
        return distinct_docs(_query(connection, "porter_bench", match_string(docsindex.query_terms(word), "and")))

    def porter_and_fill_or(word):
        terms = docsindex.query_terms(word)
        and_rows = _query(connection, "porter_bench", match_string(terms, "and"))
        or_rows = _query(connection, "porter_bench", match_string(terms, "or"))
        seen = set()
        combined = []
        for row in and_rows + or_rows:
            if row[0] in seen:
                continue
            seen.add(row[0])
            combined.append(row)
        return distinct_docs(combined)

    mapping = {
        "u61_or_all": u61_or_all,
        "u61_or_stop": u61_or_stop,
        "porter_or_stop": porter_or_stop,
        "porter_and_only": porter_and_only,
        "porter_and_fill_or": porter_and_fill_or,
    }
    if vector_engine is not None:
        def vector_only(query):
            return distinct_docs(vector_engine(query)[0])

        def hybrid_rrf(query):
            return distinct_docs(vector_engine(query)[1])

        mapping["vector_only"] = vector_only
        mapping["hybrid_rrf"] = hybrid_rrf
    return mapping


def _first_rank(docs, patterns):
    return next((i for i, d in enumerate(docs, 1) if any(t in d for t in patterns)), None)


def run(connection, limit=10, selected=None, queries=None, vector_engine=None):
    queries = QUERIES if queries is None else queries
    has_alternates = any(item.get("alternates") for item in queries)
    results = {}
    for name, fn in builders(connection, vector_engine).items():
        if selected and name not in selected:
            continue
        hits = {1: 0, 3: 0, 5: 0, 10: 0}
        acc_hits = {1: 0, 3: 0, 5: 0, 10: 0}
        mrr = 0.0
        acc_mrr = 0.0
        per_query = []
        for item in queries:
            docs = fn(item["q"])
            rank = _first_rank(docs, item["targets"])
            alternates = item.get("alternates") or []
            alt_rank = _first_rank(docs, item["targets"] + alternates) if alternates else rank
            for k in hits:
                if rank and rank <= k:
                    hits[k] += 1
                if alt_rank and alt_rank <= k:
                    acc_hits[k] += 1
            if rank and rank <= 5:
                mrr += 1.0 / rank
            if alt_rank and alt_rank <= 5:
                acc_mrr += 1.0 / alt_rank
            per_query.append((item["q"], rank, alt_rank if has_alternates else None, docs[:3]))
        n = len(queries)
        results[name] = {"hit1": hits[1], "hit3": hits[3], "hit5": hits[5], "hit10": hits[10],
                         "mrr5": mrr / n, "acc_hit1": acc_hits[1], "acc_hit3": acc_hits[3],
                         "acc_hit5": acc_hits[5], "acc_hit10": acc_hits[10],
                         "acc_mrr5": acc_mrr / n, "n": n, "per_query": per_query,
                         "has_alternates": has_alternates}
    return results


def has_bench_tables(connection):
    names = {row[0] for row in connection.execute(
        "SELECT name FROM sqlite_master WHERE type IN ('table', 'view')")}
    return {"u61_bench", "porter_bench"} <= names


def paraphrase_overlap(connection, queries=None):
    """Shared porter terms between each paraphrase query and its target documents."""
    queries = PARAPHRASE_QUERIES if queries is None else queries
    rows = []
    for item in queries:
        terms = docsindex.query_terms(item["q"])
        for target in item["targets"]:
            present = []
            for term in terms:
                try:
                    n = connection.execute(
                        "SELECT count(*) FROM porter_bench WHERE porter_bench MATCH ? AND rel_path = ?",
                        ('"{0}"'.format(term.replace('"', '""')), target),
                    ).fetchone()[0]
                except sqlite3.OperationalError:
                    n = 0
                if n:
                    present.append(term)
            rows.append((item["q"], target, len(terms), present))
    return rows


def make_bench_db(source_index, bench_path):
    """Build scratch FTS tables (unicode61 + porter) from an existing docs-index.sqlite."""
    import os
    if os.path.exists(bench_path):
        os.remove(bench_path)
    src = sqlite3.connect(str(source_index))
    dst = sqlite3.connect(str(bench_path))
    dst.execute("PRAGMA journal_mode=OFF")
    dst.execute("CREATE VIRTUAL TABLE u61_bench USING fts5(rel_path UNINDEXED, body, tokenize='unicode61')")
    dst.execute("CREATE VIRTUAL TABLE porter_bench USING fts5(rel_path UNINDEXED, body, tokenize='porter unicode61')")
    batch = []
    # the rowid of each bench row is chunks.chunk_id, so vector sidecar ids line up
    for chunk_id, rel, body in src.execute(
            "SELECT c.chunk_id, d.rel_path, c.body FROM chunks c JOIN documents d ON d.doc_id = c.doc_id "
            "WHERE d.status = 'ok'"):
        batch.append((int(chunk_id), rel, body))
        if len(batch) >= 5000:
            dst.executemany("INSERT INTO u61_bench (rowid, rel_path, body) VALUES (?, ?, ?)", batch)
            dst.executemany("INSERT INTO porter_bench (rowid, rel_path, body) VALUES (?, ?, ?)", batch)
            batch = []
    if batch:
        dst.executemany("INSERT INTO u61_bench (rowid, rel_path, body) VALUES (?, ?, ?)", batch)
        dst.executemany("INSERT INTO porter_bench (rowid, rel_path, body) VALUES (?, ?, ?)", batch)
    dst.commit()
    src.close()
    dst.close()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--index", default=str(RAG_DIR / "docs-index.sqlite"),
                        help="docs-index.sqlite, or a benchmark db with u61_bench/porter_bench tables")
    parser.add_argument("--make-bench", action="store_true",
                        help="build a scratch benchmark db from --index and exit")
    parser.add_argument("--bench", help="path to write the scratch benchmark db")
    parser.add_argument("--builders", nargs="*", help="subset of builders to run")
    parser.add_argument("--set", dest="query_set", choices=("lexical", "paraphrase", "all"),
                        default="all", help="query set to run (default: both)")
    parser.add_argument("--verify-paraphrase", action="store_true",
                        help="print the shared terms between each paraphrase query and its targets and exit")
    parser.add_argument("--vectors", help="vector sidecar for the vector_only/hybrid_rrf rows "
                                          "(default: docs-vectors.bin next to --source-index or --index)")
    parser.add_argument("--source-index", help="docs-index.sqlite the scratch bench db was built "
                                               "from (locates the default sidecar)")
    parser.add_argument("--drive", help="drive root holding AI/llama.cpp and AI/models for "
                                        "query embedding (default: $SURVIVALONASTICK_DRIVE or the drive "
                                        "containing this script)")
    parser.add_argument("--embed-model", help="embedding GGUF path for query embedding")
    arguments = parser.parse_args(argv)
    if arguments.make_bench:
        target = arguments.bench or str(Path(arguments.index).with_name("bench.sqlite"))
        make_bench_db(arguments.index, target)
        print("benchmark db written:", target)
        return 0
    connection = sqlite3.connect(arguments.index)
    if not has_bench_tables(connection):
        connection.close()
        print("no u61_bench/porter_bench tables in", arguments.index,
              "- build them first with --make-bench --bench <path>")
        return 2
    if arguments.verify_paraphrase:
        for query, target, total, present in paraphrase_overlap(connection):
            print("%-46s %2d/%d shared %-32s %s" % (query, len(present), total,
                                                    ",".join(present) or "-", target))
        connection.close()
        return 0

    vector_engine = None
    if arguments.vectors or arguments.source_index:
        vectors_path = arguments.vectors or str(
            Path(arguments.source_index).with_name(vectors.SIDECAR_NAME))
        sidecar, reason = vectors.load_sidecar(vectors_path=vectors_path,
                                               model_sha256=vectors.EMBED_MODEL_SHA256)
        if sidecar is None:
            print("vector_only/hybrid_rrf rows skipped: %s" % reason, file=sys.stderr)
        elif sidecar.count <= 0:
            print("vector_only/hybrid_rrf rows skipped: vector sidecar is empty", file=sys.stderr)
        else:
            def _embed(text):
                return vectors.embed_prefixed_vector(
                    text, drive_root=arguments.drive, model_path=arguments.embed_model)
            vector_engine = make_vector_engine(sidecar, _embed, connection)

    sets = ("lexical", "paraphrase") if arguments.query_set == "all" else (arguments.query_set,)
    try:
        for set_name in sets:
            try:
                results = run(connection, selected=arguments.builders,
                              queries=QUERY_SETS[set_name], vector_engine=vector_engine)
            except (vectors.EmbedUnavailable, vectors.EmbedError, vectors.EmbedOverflow) as exc:
                print("vector_only/hybrid_rrf rows skipped: %s" % exc, file=sys.stderr)
                vector_engine = None
                results = run(connection, selected=arguments.builders,
                              queries=QUERY_SETS[set_name])
            print("== %s set (%d queries) ==" % (set_name, len(QUERY_SETS[set_name])))
            has_alternates = any(row.get("has_alternates") for row in results.values())
            if has_alternates:
                print("%-22s %7s %7s %7s %8s %8s | %7s %8s %9s" % (
                    "builder", "hit@1", "hit@3", "hit@5", "hit@10", "MRR@5",
                    "acc@5", "acc@10", "accMRR@5"))
            else:
                print("%-22s %7s %7s %7s %8s %8s" % ("builder", "hit@1", "hit@3", "hit@5", "hit@10", "MRR@5"))
            for name, row in results.items():
                n = row["n"]
                if has_alternates:
                    print("%-22s %3d/%-3d %3d/%-3d %3d/%-3d %4d/%-3d %8.3f | %3d/%-3d %4d/%-3d %9.3f" % (
                        name, row["hit1"], n, row["hit3"], n, row["hit5"], n, row["hit10"], n, row["mrr5"],
                        row["acc_hit5"], n, row["acc_hit10"], n, row["acc_mrr5"]))
                else:
                    print("%-22s %3d/%-3d %3d/%-3d %3d/%-3d %4d/%-3d %8.3f" % (
                        name, row["hit1"], n, row["hit3"], n, row["hit5"], n, row["hit10"], n, row["mrr5"]))
    finally:
        connection.close()
        try:
            vectors.stop_shared_embed_server()
        except Exception:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
