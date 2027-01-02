-- The passages the gate withholds for the session's case among the query's best matches in the whole retrieval pool,
-- with the fields that would let them through: required but not observed, or observed but not precise enough for a
-- value rule. A passage a recorded value excludes (not applicable, rag/0012) is left out: recording more would not
-- unlock it. Same query and ranking as chat_search.sql, so the count describes the search the model ran. Counted
-- for a notice written by code; never sent to a model.

WITH text_query AS (
    SELECT replace(plainto_tsquery('pg_catalog.english', @query)::text, ' & ', ' | ')::tsquery AS q
),
best AS (
    SELECT g.chunk_id, g.req_prerequisites, g.req_values
    FROM rag.guideline_chunks g CROSS JOIN text_query t
    WHERE g.corpus_version = @version
      AND g.chunk_type = ANY (@types)
      AND g.tsv @@ t.q
    ORDER BY ts_rank_cd(g.tsv, t.q) DESC, g.chunk_id COLLATE "C"
    LIMIT @limit
),
judged AS (
    SELECT b.chunk_id,
           ARRAY(SELECT f FROM unnest(b.req_prerequisites) AS f WHERE NOT f = ANY (@observed::text[])
                 UNION
                 SELECT r.key FROM jsonb_each(b.req_values) AS r
                 WHERE @leaves::jsonb ? r.key AND NOT ((@leaves::jsonb -> r.key) <@ r.value)
                 ORDER BY 1) AS missing,
           EXISTS (SELECT 1 FROM jsonb_each(b.req_values) AS r
                   WHERE @leaves::jsonb ? r.key
                     AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements_text(@leaves::jsonb -> r.key) AS v WHERE r.value ? v)) AS excluded
    FROM best b
)
SELECT chunk_id AS "ChunkId", missing AS "MissingFields"
FROM judged
WHERE cardinality(missing) > 0 AND NOT excluded
ORDER BY chunk_id COLLATE "C";
