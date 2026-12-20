-- The chat's search_guideline tool: the lexical arm of retrieve.sql over the same retrieval pool, with the gate in
-- SQL. Req(d) must be within the session's observed fields, and each value rule (rag/0012) must hold every precise
-- value recorded for its field (@leaves, {"field": [values]}); a rule on a field with no recorded value never
-- passes. So whatever query the model writes, a passage the answer withheld or that does not apply never comes
-- back (demo decision 49, decision 88). Lexical only: the dense arm needs a vector for free text, which would be a
-- paid embedding call per question; it is not built. mentioned_fields (never gating) goes with each passage for chat v3's
-- depends-on notice.

WITH pool AS (
    SELECT g.chunk_id, g.chunk_hash, g.text, g.tsv, g.mentioned_fields
    FROM rag.guideline_chunks g
    WHERE g.corpus_version = @version
      AND g.chunk_type = ANY (@types)
      AND g.req_prerequisites <@ @observed::text[]
      AND NOT EXISTS (SELECT 1 FROM jsonb_each(g.req_values) AS r
                      WHERE NOT coalesce((@leaves::jsonb -> r.key) <@ r.value, false))
),
text_query AS (
    SELECT replace(plainto_tsquery('pg_catalog.english', @query)::text, ' & ', ' | ')::tsquery AS q
)
SELECT p.chunk_id   AS "ChunkId",
       p.chunk_hash AS "ChunkHash",
       p.text       AS "Text",
       p.mentioned_fields AS "MentionedFields"
FROM pool p CROSS JOIN text_query t
WHERE p.tsv @@ t.q
ORDER BY ts_rank_cd(p.tsv, t.q) DESC, p.chunk_id COLLATE "C"
LIMIT @limit;
