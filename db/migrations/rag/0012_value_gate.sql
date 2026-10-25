-- The value-aware gate (decisions 88-90): the values of each required field a recommendation applies to, two new
-- clinical fields (toe deformity, previous plantar ulcer), the gate's not-applicable verdicts, and a chat's
-- observed values. New columns default to empty, so earlier versions' rows (r2, frozen) mean what they meant.

-- The keys of a JSON object, sorted; for CHECKs, which cannot hold a subquery.
CREATE FUNCTION rag.jsonb_keys(j jsonb) RETURNS text[] LANGUAGE sql IMMUTABLE STRICT
    AS $$ SELECT coalesce(array_agg(k ORDER BY k), '{}') FROM jsonb_object_keys(j) AS k $$;

-- {"field": ["value", ...], ...} with at least one value per field.
CREATE FUNCTION rag.is_value_lists(j jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE STRICT
    AS $$ SELECT jsonb_typeof(j) = 'object' AND NOT EXISTS (
              SELECT 1 FROM jsonb_each(j) AS e
              WHERE jsonb_typeof(e.value) <> 'array' OR jsonb_array_length(e.value) = 0
                 OR EXISTS (SELECT 1 FROM jsonb_array_elements(e.value) AS v WHERE jsonb_typeof(v) <> 'string')) $$;

-- req_values holds precise values only (an ulcer-site group is expanded when the corpus is built).
ALTER TABLE rag.guideline_chunks
    ADD COLUMN req_values jsonb NOT NULL DEFAULT '{}',
    DROP CONSTRAINT req_prerequisites_vocabulary,
    ADD CONSTRAINT req_prerequisites_vocabulary CHECK (req_prerequisites <@ ARRAY[
        'ulcerLocation', 'protectiveSensation', 'pedalPulses', 'probeToBone', 'infectionGrade',
        'toeDeformity', 'previousPlantarUlcer', 'healingTrajectory']::text[]),
    ADD CONSTRAINT req_values_are_value_lists CHECK (rag.is_value_lists(req_values)),
    ADD CONSTRAINT req_values_only_on_required_fields CHECK (rag.jsonb_keys(req_values) <@ req_prerequisites);

-- A not-applicable verdict: excluded by a recorded value, so nothing is missing and it is not admissible.
ALTER TABLE rag.retrievals
    ADD COLUMN not_applicable_fields text[] NOT NULL DEFAULT '{}',
    DROP CONSTRAINT admissible_iff_nothing_missing,
    ADD CONSTRAINT admissible_iff_nothing_missing_or_excluded CHECK (
        admissible = (cardinality(missing_fields) = 0 AND cardinality(not_applicable_fields) = 0)),
    ADD CONSTRAINT excluded_has_nothing_missing CHECK (
        cardinality(not_applicable_fields) = 0 OR cardinality(missing_fields) = 0);

-- What a chat's gated search compares against the value rules, as {"field": "recorded value"}.
ALTER TABLE rag.chat_contexts
    ADD COLUMN observed_values jsonb NOT NULL DEFAULT '{}',
    ADD CONSTRAINT observed_values_is_object CHECK (jsonb_typeof(observed_values) = 'object');
