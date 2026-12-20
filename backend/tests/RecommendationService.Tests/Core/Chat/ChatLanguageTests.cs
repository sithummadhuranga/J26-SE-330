// Follow-up chat: which language a clinician's question is in (demo decision 47). Detection is
// by Unicode script only; an explicit choice from the clinician always wins over detection.

using WoundRag.Core.Chat;

namespace RecommendationService.Tests.Core.Chat;

public class ChatLanguageTests
{
    [Theory]
    [InlineData("What does the guideline say about offloading?", ChatLanguage.English)]
    [InlineData("පාදයේ තුවාලයට කුමක් කළ යුතුද?", ChatLanguage.Sinhala)]
    [InlineData("காயத்துக்கு என்ன செய்ய வேண்டும்?", ChatLanguage.Tamil)]
    public void The_script_with_the_most_letters_decides(string question, string expected)
    {
        Assert.Equal(expected, ChatLanguage.Detect(question));
    }

    [Fact]
    public void English_clinical_terms_inside_a_Sinhala_question_keep_it_Sinhala()
    {
        Assert.Equal(ChatLanguage.Sinhala, ChatLanguage.Detect("offloading ගැන මාර්ගෝපදේශය කියන්නේ මොනවාද?"));
    }

    [Fact]
    public void Romanised_Sinhala_is_read_as_English()
    {
        // A known limit, recorded in demo decision 47: Latin letters are Latin letters. The clinician
        // can still pick Sinhala explicitly.
        Assert.Equal(ChatLanguage.English, ChatLanguage.Detect("offloading gana mokakda kiyanne"));
    }

    [Fact]
    public void A_question_with_no_letters_is_English()
    {
        Assert.Equal(ChatLanguage.English, ChatLanguage.Detect("??? 123"));
    }

    [Theory]
    [InlineData("auto", "පාදය", ChatLanguage.Sinhala)]
    [InlineData("ta", "What about pulses?", ChatLanguage.Tamil)]
    [InlineData("si", "What about pulses?", ChatLanguage.Sinhala)]
    [InlineData("en", "පාදය", ChatLanguage.English)]
    public void An_explicit_choice_wins_over_detection(string choice, string question, string expected)
    {
        Assert.Equal(expected, ChatLanguage.Resolve(choice, question));
    }

    // Live test, 19 Oct 2026: "tell me in sinhala pls" typed in English letters was answered in English.
    [Theory]
    [InlineData("what is offloading tell me in sinhala pls", ChatLanguage.Sinhala)]
    [InlineData("can you tell me about footwear in sinhala pls", ChatLanguage.Sinhala)]
    [InlineData("Explain offloading in Sinhalese", ChatLanguage.Sinhala)]
    [InlineData("answer in tamil please: what about footwear?", ChatLanguage.Tamil)]
    [InlineData("footwear ගැන සිංහලෙන් කියන්න", ChatLanguage.Sinhala)]
    [InlineData("footwear about தமிழில் please", ChatLanguage.Tamil)]
    [InlineData("Are Sinhala patients treated differently?", ChatLanguage.English)]
    public void On_auto_a_language_asked_for_in_the_question_is_used(string question, string expected)
    {
        Assert.Equal(expected, ChatLanguage.Resolve(ChatLanguage.Auto, question));
    }

    // Phone test, 20 Dec 2026: "translated to sinhala" was not seen as a request and the model refused it as a rules
    // request. With "translate", "to" is a request too; without it, "to Sinhala" is not.
    [Theory]
    [InlineData("can you give me those previously told recommendations translated to sinhala pls", ChatLanguage.Sinhala)]
    [InlineData("translate this into Tamil", ChatLanguage.Tamil)]
    [InlineData("please translate the points to Sinhala language", ChatLanguage.Sinhala)]
    [InlineData("footwear ගැන සිංහලට කියන්න", ChatLanguage.Sinhala)]
    [InlineData("Does this apply to Sinhala patients?", ChatLanguage.English)]
    public void On_auto_a_translate_request_names_the_language(string question, string expected)
    {
        Assert.Equal(expected, ChatLanguage.Resolve(ChatLanguage.Auto, question));
    }

    [Theory]
    [InlineData("can you give me those previously told recommendations translated to sinhala pls",
        "can you give me those previously told recommendations translated")]
    [InlineData("translate this into Tamil", "translate this")]
    [InlineData("Does this apply to Sinhala patients?", "Does this apply to Sinhala patients?")]
    public void Only_the_language_part_of_a_translate_request_is_taken_out(string question, string expected)
    {
        Assert.Equal(expected, ChatLanguage.WithoutRequest(question));
    }

    [Theory]
    [InlineData(ChatLanguage.Auto, "can you give me those previously told recommendations translated to sinhala pls", ChatLanguage.Sinhala)]
    [InlineData(ChatLanguage.English, "translate those to Tamil", ChatLanguage.Tamil)]
    [InlineData(ChatLanguage.Auto, "repeat that in sinhala", ChatLanguage.Sinhala)]
    [InlineData(ChatLanguage.Sinhala, "translate the previous answer", ChatLanguage.Sinhala)]
    [InlineData(ChatLanguage.Auto, "පෙර පිළිතුර පරිවර්තනය කරන්න", ChatLanguage.Sinhala)]
    [InlineData(ChatLanguage.Auto, "translate it to English", ChatLanguage.English)]
    [InlineData(ChatLanguage.Auto, "translate the previous answer", null)]
    [InlineData(ChatLanguage.Auto, "what is offloading in sinhala", null)]
    [InlineData(ChatLanguage.Auto, "the ulcer is infected again, what now in sinhala", null)]
    public void A_request_to_show_an_earlier_reply_in_a_language_is_recognised(string choice, string question, string? expected)
    {
        Assert.Equal(expected, ChatLanguage.RepeatTarget(choice, question));
    }

    [Fact]
    public void The_choice_in_the_menu_still_wins_over_a_request_in_the_text()
    {
        Assert.Equal(ChatLanguage.English, ChatLanguage.Resolve(ChatLanguage.English, "footwear in sinhala pls"));
    }

    [Theory]
    [InlineData("what is offloading tell me in sinhala pls", "what is offloading")]
    [InlineData("can you tell me about footwear in sinhala pls", "can you tell me about footwear")]
    [InlineData("answer in tamil please: what about footwear?", "what about footwear?")]
    [InlineData("Are Sinhala patients treated differently?", "Are Sinhala patients treated differently?")]
    [InlineData("in sinhala please", "in sinhala please")]
    public void The_request_itself_is_taken_out_of_the_question_the_model_sees(string question, string expected)
    {
        Assert.Equal(expected, ChatLanguage.WithoutRequest(question));
    }

    [Fact]
    public void An_unknown_choice_is_refused()
    {
        Assert.Throws<ArgumentException>(() => ChatLanguage.Resolve("fr", "question"));
    }

    [Theory]
    [InlineData("offloading device for plantar ulcer", true)]
    [InlineData("පාදය offloading", false)]
    [InlineData("காயம்", false)]
    public void A_search_query_must_be_in_Latin_script(string query, bool accepted)
    {
        // Measured 18 Oct 2026: Qwen 3.7 Flash wrote its search query in Sinhala although the
        // tool asked for English. The lexical arm is English-stemmed, so code checks it.
        Assert.Equal(accepted, ChatLanguage.IsLatinOnly(query));
    }
}
