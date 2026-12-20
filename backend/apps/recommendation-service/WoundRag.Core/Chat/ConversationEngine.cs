// One chat v3 turn (decisions 100–103): scrub; answer in English with the bounded tool loop, stopping early when no
// model would be left to check the answer; read the strict v3 format (provenance unchanged: one bad tag rejects the
// reply); one check by the other family for the talk and every point; drop or block by the drop rules; translate
// line by line and check each line; then add code's notices. Nothing the model wrote reaches the screen unchecked:
// talk that fails or cannot be checked is replaced by a fixed line, and refusals are fixed texts chosen by reason.
// ChatTurnEngine (v2) is kept unchanged as the comparison's baseline; the service switches only after R3.

using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Chat.Evidence;
using WoundRag.Core.Chat.Privacy;
using WoundRag.Core.Chat.Prompts;
using WoundRag.Core.Gating;
using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat;

// Runs chat v3 turns: the first reachable model answers, a model of another family not down in this turn checks.
// glossary: whether the translation prompts carry TranslationGlossary (the R3 run measures both). checkInstructions: the
// checker's text (ReplyVerification.Instructions unless a comparison passes an earlier version).
public sealed class ConversationEngine(IReadOnlyList<IChatModel> models, string instructions = ConversationPrompt.Instructions,
    bool glossary = true, string checkInstructions = ReplyVerification.Instructions)
{
    public async Task<ChatTurnResult> RunAsync(ChatTurnInput input, EvidencePack pack, IGuidelineSearch search, CancellationToken ct)
    {
        var scrub = PatientDetailScrubber.Scrub(input.Question);
        var language = ChatLanguage.Resolve(input.LanguageChoice, scrub.Text);
        var texts = ChatTexts.For(language);
        var replies = ChatTexts.Replies(language);
        var messages = ConversationPrompt.Build(input.Findings, pack.All, input.History, scrub.Text, instructions);

        // "translate those to Sinhala" (refused as a rules request on 20 Dec 2026): the last answer's checked English
        // points are shown again in the language asked for. No answer is written, so nothing new needs the support check.
        if (ChatLanguage.RepeatTarget(input.LanguageChoice, scrub.Text) is { } target && LastAnswer(input.History) is { } previous)
            return await RepeatAsync(input, pack, scrub, previous, target, ChatPrompt.Hash(messages), ct);

        var turn = new Turn(input, scrub, language, texts, replies, ChatPrompt.Hash(messages));

        // Answer. Decision 103: a model answers only if another model, not down in this turn, is left to check it.
        var down = new HashSet<IChatModel>(ReferenceEqualityComparer.Instance);
        IChatModel? answering = null;
        AgentRun? run = null;
        var work = pack;
        GuidelineSearchTool? tool = null;
        foreach (var model in models)
        {
            if (!models.Any(m => !ReferenceEquals(m, model) && !down.Contains(m)))
                return turn.Failed(ChatOutcome.Unavailable, texts.Unavailable,
                    down.Count == 0 ? "no independent verifier is configured" : "stopped early: no model is left to check an answer");
            work = pack.Copy();
            tool = new GuidelineSearchTool(work, search);
            run = await AgentLoop.RunAsync(model, messages, tool, ct);
            turn.Calls.AddRange(run.Calls);
            if (run.Status == AgentStatus.Unavailable)
            {
                down.Add(model);
                continue;
            }
            answering = model;
            break;
        }
        if (answering is null || run is null || tool is null)
            return turn.Failed(ChatOutcome.Unavailable, texts.Unavailable, run?.Problem ?? "no model is configured");

        turn.AnsweredBy = answering.Model;
        turn.Searches = tool.Searches;
        if (run.Status == AgentStatus.Rejected)
        {
            turn.Alert = run.Calls[^1].Reply.Status == ReplyStatus.Rejected;
            return turn.Failed(ChatOutcome.Blocked, texts.Blocked, run.Problem);
        }

        // Format and provenance.
        var read = ReplyReader.Read(run.Text!, work.Tags);
        switch (read.Kind)
        {
            case ReplyKind.Rejected:
                return turn.Failed(ChatOutcome.Blocked, texts.Blocked, read.Problem);
            case ReplyKind.NotCovered:
                turn.TopicNotice = await ChatTurnEngine.TopicNoticeAsync(tool.Searches, search, texts, ct);
                return turn.Refused(ChatOutcome.NotCovered, texts.NotCovered, ReplyReader.TypeNotCovered, null);
            case ReplyKind.OutOfScope:
                return turn.Refused(ChatOutcome.OutOfScope, replies.Refusal(read.Reason) ?? texts.OutOfScope, ReplyReader.TypeOutOfScope,
                    read.Reason);
        }

        // One check of the talk and every point (decision 100). Talk over the limit is replaced without asking.
        var verifier = models.First(m => !ReferenceEquals(m, answering) && !down.Contains(m));
        var talkToCheck = read.Talk is not null && !read.TalkNeedsReplacing ? read.Talk : null;
        var talkClean = false;
        IReadOnlyList<bool> supported = [];
        string? problem = null;
        if (talkToCheck is not null || read.Points.Count > 0)
        {
            var check = await CheckReplyAsync(verifier, talkToCheck, read.Points, work.TextByTag, checkInstructions, turn.Calls, ct);
            var verdict = check.Status == ReplyStatus.Ok ? ReplyVerification.Read(check.Text ?? "", talkToCheck is not null, read.Points.Count) : null;
            if (verdict is not { Readable: true })
            {
                problem = verdict is null ? "verifier " + ChatTurnEngine.Failure(check) : "verifier: " + verdict.Problem;
                // A point is never shown unchecked; a talk-only reply falls back to the neutral line.
                if (read.Points.Count > 0) return turn.Failed(ChatOutcome.Blocked, texts.Blocked, problem);
            }
            else
            {
                talkClean = verdict.TalkClean == true;
                supported = verdict.Supported;
            }
        }

        // Decision 101.
        var decision = DropPolicy.Decide(read.Kind, read.Points, supported);
        if (decision.BlockReason is not null) return turn.Failed(ChatOutcome.Blocked, texts.Blocked, "verifier: " + decision.BlockReason);
        var kept = decision.Kept;

        var talkReplaced = talkToCheck is null || !talkClean;
        var englishTalk = talkReplaced ? ChatTexts.Replies(ChatLanguage.English).NeutralTalk(read.Kind) : talkToCheck!;
        var english = kept.Select(p => p.Item).ToList();
        var notes = PointNotices(kept, work, input.Observed, replies);

        // Translation, line by line (plan rule 10). Neutral talk is a fixed text, already in the shown language.
        var shownTalk = talkReplaced ? replies.NeutralTalk(read.Kind) : englishTalk;
        IReadOnlyList<AnswerItem> shown = english;
        var shownLanguage = language;
        string? translationNote = null;
        string? translationProblem = null;
        var modelTalk = talkReplaced ? null : englishTalk;
        if (language != ChatLanguage.English && (modelTalk is not null || kept.Count > 0))
        {
            var (translation, same, failure) = await TranslateAsync(language, modelTalk, kept, answering, verifier, turn.Calls, ct);
            if (failure is not null)
            {
                translationProblem = failure;
                translationNote = texts.TranslationUnverified;
                shownLanguage = ChatLanguage.English;
                shownTalk = englishTalk;
            }
            else
            {
                var offset = modelTalk is null ? 0 : 1;
                if (modelTalk is not null) shownTalk = same![0] ? translation!.Talk! : replies.NeutralTalk(read.Kind);
                shown = [.. kept.Select((p, i) => same![offset + i] ? translation!.Points[i] : p.Item)];
                var different = Enumerable.Range(0, same!.Count).Where(i => !same[i]).Select(i => i + 1).ToList();
                if (different.Count > 0) translationProblem = "equivalence: line " + string.Join(", ", different) + " different";
                if (Enumerable.Range(offset, kept.Count).Any(i => !same[i])) translationNote = replies.TranslationPartial;
            }
        }

        if (read.Kind is ReplyKind.Answer or ReplyKind.Clarify)
            turn.TopicNotice = await ChatTurnEngine.TopicNoticeAsync(tool.Searches, search, texts, ct);
        var (outcome, type) = read.Kind switch
        {
            ReplyKind.Answer => (ChatOutcome.Answered, ReplyReader.TypeAnswer),
            ReplyKind.Chat => (ChatOutcome.Chat, ReplyReader.TypeChat),
            _ => (ChatOutcome.Clarify, ReplyReader.TypeClarify),
        };
        var details = new ReplyDetails(type, null, englishTalk, shownTalk, talkReplaced, [.. kept.Select(p => p.Kind)], notes, decision.Dropped);
        return turn.Replied(outcome, english, shown, shownLanguage, translationNote, translationProblem, decision.Dropped.Count,
            safetyLine: read.Kind == ReplyKind.Answer && kept.Count > 0, work.AddedSince(pack.All.Count), details, problem);
    }

    // The newest answered chat v3 turn: one with points whose kinds were stored. A turn from before chat v3 has no
    // kinds, so it is never repeated; the question then goes to the model like any other.
    private static PastTurn? LastAnswer(IReadOnlyList<PastTurn> history) =>
        history.LastOrDefault(t => t.Outcome == ChatOutcome.Answered && t.English.Count > 0 && t.Kinds is { } k && k.Count == t.English.Count);

    // The repeated answer: the same English points, tags and talk, translated line by line and checked by a model of
    // another family exactly as a new answer's translation is (plan rule 10). Depends-on notes and the safety line are
    // code's, worked out again. A talk that was code's neutral line is shown as the neutral line in the new language.
    // If the translation fails or cannot be checked, the English is shown with the unverified-translation notice.
    private async Task<ChatTurnResult> RepeatAsync(ChatTurnInput input, EvidencePack pack, ScrubResult scrub, PastTurn previous,
        string language, string promptHash, CancellationToken ct)
    {
        var texts = ChatTexts.For(language);
        var replies = ChatTexts.Replies(language);
        var turn = new Turn(input, scrub, language, texts, replies, promptHash);
        var points = previous.English.Select((item, i) => new ReplyPoint(previous.Kinds![i], item)).ToList();
        var englishNeutral = ChatTexts.Replies(ChatLanguage.English).NeutralTalk(ReplyKind.Answer);
        var talkReplaced = previous.Talk is null || previous.Talk == englishNeutral;
        var englishTalk = talkReplaced ? englishNeutral : previous.Talk!;
        var modelTalk = talkReplaced ? null : englishTalk;

        var shownTalk = talkReplaced ? replies.NeutralTalk(ReplyKind.Answer) : englishTalk;
        IReadOnlyList<AnswerItem> shown = previous.English;
        var shownLanguage = language;
        string? translationNote = null;
        string? translationProblem = null;
        if (language != ChatLanguage.English)
        {
            var translator = models.Count > 0 ? models[0] : null;
            var verifier = models.Skip(1).FirstOrDefault();
            var (translation, same, failure) = translator is null || verifier is null
                ? (null, null, "no independent verifier is configured")
                : await TranslateAsync(language, modelTalk, points, translator, verifier, turn.Calls, ct);
            turn.AnsweredBy = translator?.Model;
            if (failure is not null)
            {
                translationProblem = failure;
                translationNote = texts.TranslationUnverified;
                shownLanguage = ChatLanguage.English;
                shownTalk = englishTalk;
            }
            else
            {
                var offset = modelTalk is null ? 0 : 1;
                if (modelTalk is not null) shownTalk = same![0] ? translation!.Talk! : replies.NeutralTalk(ReplyKind.Answer);
                shown = [.. points.Select((p, i) => same![offset + i] ? translation!.Points[i] : p.Item)];
                var different = Enumerable.Range(0, same!.Count).Where(i => !same[i]).Select(i => i + 1).ToList();
                if (different.Count > 0) translationProblem = "equivalence: line " + string.Join(", ", different) + " different";
                if (Enumerable.Range(offset, points.Count).Any(i => !same[i])) translationNote = replies.TranslationPartial;
            }
        }

        var notes = PointNotices(points, pack, input.Observed, replies);
        var details = new ReplyDetails(ReplyReader.TypeAnswer, null, englishTalk, shownTalk, talkReplaced, previous.Kinds!, notes, []);
        return turn.Replied(ChatOutcome.Answered, previous.English, shown, shownLanguage, translationNote, translationProblem, 0,
            safetyLine: true, [], details, null);
    }

    // The depends-on notice per shown point: the fields its passages mention outside their population clause that the
    // assessment did not record. Null for a point with none, and for every point when Obs(x) was not given.
    private static List<string?> PointNotices(IReadOnlyList<ReplyPoint> points, EvidencePack work, IReadOnlyList<string>? observed,
        ReplyTextSet replies)
    {
        if (observed is null) return [.. points.Select(_ => (string?)null)];
        var byTag = work.All.ToDictionary(p => p.Tag, StringComparer.Ordinal);
        return [.. points.Select(point =>
        {
            var mentioned = point.Item.Cite.SelectMany(tag => byTag[tag].MentionedFields ?? []).ToHashSet(StringComparer.Ordinal);
            var missing = GateFields.Gateable.Where(f => mentioned.Contains(f) && !observed.Contains(f)).Select(GateFields.DisplayName).ToList();
            return missing.Count == 0 ? null : replies.DependsOn(missing);
        })];
    }

    private async Task<(ReplyTranslationResult? Translation, IReadOnlyList<bool>? Same, string? Problem)> TranslateAsync(string language,
        string? talk, IReadOnlyList<ReplyPoint> points, IChatModel translator, IChatModel verifier, List<ModelCall> calls, CancellationToken ct)
    {
        var reply = await ChatTurnEngine.CallAsync(translator, ChatPurpose.Translate, ReplyTranslation.Prompt(language, talk, points, glossary), calls, ct);
        if (reply.Status != ReplyStatus.Ok) return (null, null, "translator " + ChatTurnEngine.Failure(reply));
        var translation = ReplyTranslation.Read(reply.Text ?? "", talk, points);
        if (translation.Problem is not null) return (null, null, "structure: " + translation.Problem);

        var check = await ChatTurnEngine.CheckAsync(verifier, ChatPurpose.VerifyTranslation,
            ReplyTranslation.EquivalencePrompt(language, talk, points, translation, glossary), AnswerVerification.Same, AnswerVerification.Different,
            calls, ct);
        if (check.Status != ReplyStatus.Ok) return (null, null, "verifier " + ChatTurnEngine.Failure(check));
        var same = ReplyTranslation.ReadEquivalence(check.Text ?? "", points.Count + (talk is null ? 0 : 1));
        return same is null ? (null, null, "equivalence: unreadable verdict") : (translation, same, null);
    }

    // A checker that offers chat v3's structured verdicts (IReplyVerdictModel) is asked for them; any other model
    // answers the same prompt in lines. The same strict reader reads both.
    private static async Task<ChatReply> CheckReplyAsync(IChatModel verifier, string? talk, IReadOnlyList<ReplyPoint> points,
        IReadOnlyDictionary<string, string> passages, string instructions, List<ModelCall> calls, CancellationToken ct)
    {
        var prompt = ReplyVerification.Prompt(talk, points, passages, instructions);
        if (verifier is not IReplyVerdictModel structured) return await ChatTurnEngine.CallAsync(verifier, ChatPurpose.Verify, prompt, calls, ct);
        var reply = await structured.ReplyVerdictsAsync(prompt, talk is not null, ct);
        calls.Add(new ModelCall(ChatPurpose.Verify, verifier.Provider, verifier.Model, reply));
        return reply;
    }

    // Collects what every outcome shares, and adds code's notices in one place.
    private sealed class Turn(ChatTurnInput input, ScrubResult scrub, string language, ChatTextSet texts, ReplyTextSet replies,
        string promptHash)
    {
        public List<ModelCall> Calls { get; } = [];
        public string? AnsweredBy { get; set; }
        public bool Alert { get; set; }
        public IReadOnlyList<SearchRecord> Searches { get; set; } = [];
        public string? TopicNotice { get; set; }

        public ChatTurnResult Failed(string outcome, string message, string? problem) =>
            Build(outcome, [], [], language, message, problem, [], [], [], null, null);

        public ChatTurnResult Refused(string outcome, string message, string type, string? reason) =>
            Build(outcome, [], [], language, message, null, [], [], [], null, new ReplyDetails(type, reason, null, null, false, [], [], []));

        public ChatTurnResult Replied(string outcome, IReadOnlyList<AnswerItem> english, IReadOnlyList<AnswerItem> shown, string shownLanguage,
            string? translationNote, string? translationProblem, int dropped, bool safetyLine, IReadOnlyList<EvidencePassage> newEvidence,
            ReplyDetails details, string? problem)
        {
            var leading = new List<string>();
            if (translationNote is not null) leading.Add(translationNote);
            if (dropped > 0) leading.Add(replies.PointsRemoved(dropped));
            return Build(outcome, english, shown, shownLanguage, null, problem, leading, safetyLine ? [replies.SafetyLine] : [], newEvidence,
                translationProblem, details);
        }

        private ChatTurnResult Build(string outcome, IReadOnlyList<AnswerItem> english, IReadOnlyList<AnswerItem> shown, string shownLanguage,
            string? message, string? problem, IReadOnlyList<string> leading, IReadOnlyList<string> trailing,
            IReadOnlyList<EvidencePassage> newEvidence, string? translationProblem, ReplyDetails? details)
        {
            var notices = new List<string>(leading);
            if (TopicNotice is not null) notices.Add(TopicNotice);
            if (input.WithheldFields.Count > 0) notices.Add(texts.Withheld([.. input.WithheldFields.Select(GateFields.DisplayName)]));
            if (scrub.Removed.Count > 0) notices.Add(texts.Removed(scrub.Removed));
            notices.AddRange(trailing);
            return new ChatTurnResult(outcome, language, scrub, english, shown, shownLanguage, message, notices, problem, Alert, AnsweredBy,
                Calls, newEvidence, Searches, promptHash, translationProblem, details);
        }
    }
}
