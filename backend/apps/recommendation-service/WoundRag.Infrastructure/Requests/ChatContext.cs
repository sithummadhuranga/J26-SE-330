// What a follow-up chat on this answer needs and the stored hashes cannot give back: the findings line (fixed
// phrases), the observed fields and their values the chat's search gates on, and the fields the answer withheld. No
// identifiers: the values are the fixed contract words (sites, present/absent, stalled).

namespace WoundRag.Infrastructure.Requests;

public sealed record ChatContext(string Findings, IReadOnlyList<string> Observed, IReadOnlyList<string> Withheld,
    IReadOnlyDictionary<string, string>? Values = null);
