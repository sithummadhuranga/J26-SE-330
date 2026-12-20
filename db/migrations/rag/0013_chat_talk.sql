-- Chat v3 (decisions 100-103; draft rag-chat 0.2): a turn also keeps its reply type, a refusal's reason, the talk as
-- checked (English) and as shown, whether code replaced the model's talk, and the points the checker dropped
-- (decision 101; kept for the audit, never shown). Each point's kind and depends-on notice go inside the existing
-- english and shown JSON items ({text, cite, kind, note}). Turns stored before this migration keep NULL in the new
-- columns and '[]' in dropped. The table stays append-only.

ALTER TABLE rag.chat_turns
    ADD COLUMN reply_type    text,
    ADD COLUMN reason        text,
    ADD COLUMN talk          text,                  -- as checked, in English (the model's or code's neutral line)
    ADD COLUMN shown_talk    text,                  -- as shown, in the shown language
    ADD COLUMN talk_replaced boolean,               -- true: code's neutral line, not the model's talk
    ADD COLUMN dropped       jsonb NOT NULL DEFAULT '[]';  -- [{text, cite, kind}] removed by the checker

ALTER TABLE rag.chat_turns
    DROP CONSTRAINT outcome_known,
    ADD CONSTRAINT outcome_known CHECK (
        outcome IN ('answered', 'not_covered', 'out_of_scope', 'blocked', 'unavailable', 'chat', 'clarify')),
    -- Replaces answered_shows_statements: an answer shows statements and no fixed message; chat shows talk only;
    -- clarify shows talk and at most its checked points; every other turn shows a fixed message, not statements.
    DROP CONSTRAINT answered_shows_statements,
    ADD CONSTRAINT shown_matches_outcome CHECK (
        CASE outcome
            WHEN 'answered' THEN message IS NULL AND jsonb_array_length(shown) > 0
            WHEN 'chat' THEN message IS NULL AND jsonb_array_length(shown) = 0 AND shown_talk IS NOT NULL
            WHEN 'clarify' THEN message IS NULL AND shown_talk IS NOT NULL
            ELSE NOT (message IS NULL AND jsonb_array_length(shown) > 0)
        END),
    ADD CONSTRAINT reply_type_known CHECK (
        reply_type IS NULL OR reply_type IN ('answer', 'chat', 'clarify', 'out_of_scope', 'not_covered')),
    ADD CONSTRAINT reason_only_with_a_refusal CHECK (
        reason IS NULL OR (reply_type = 'out_of_scope'
            AND reason IN ('dose', 'diagnosis', 'other_condition', 'unrelated', 'other_findings', 'rules'))),
    ADD CONSTRAINT talk_kept_whole CHECK (
        (talk IS NULL) = (shown_talk IS NULL) AND (talk IS NULL) = (talk_replaced IS NULL)),
    ADD CONSTRAINT dropped_is_array CHECK (jsonb_typeof(dropped) = 'array');
