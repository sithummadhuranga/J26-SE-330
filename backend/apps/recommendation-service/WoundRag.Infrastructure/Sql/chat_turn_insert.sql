-- One turn. If another question already took this number, nothing is written and the caller answers 409. The chat v3
-- columns (rag/0013) are NULL for a turn that has no reply details.

INSERT INTO rag.chat_turns (chat_session_id, turn_number, question, removed, language, outcome, english, shown,
                            shown_language, message, notices, answered_by, problem, prompt_hash, created_at,
                            reply_type, reason, talk, shown_talk, talk_replaced, dropped)
VALUES (@sessionId, @number, @question, @removed, @language, @outcome, @english::jsonb, @shown::jsonb,
        @shownLanguage, @message, @notices::jsonb, @answeredBy, @problem, @promptHash, @createdAt,
        @replyType, @reason, @talk, @shownTalk, @talkReplaced, @dropped::jsonb)
ON CONFLICT (chat_session_id, turn_number) DO NOTHING
RETURNING turn_number;
