// The adapters' shared POST: one deadline per attempt, and failures as statuses the chain understands (429, 5xx,
// timeout and connection failures are outages; any other HTTP failure is a rejection). Never throws for a failure,
// only when the caller cancels.

using System.Diagnostics;
using System.Text.Json;
using WoundRag.Core.Generation;

namespace WoundRag.Infrastructure.Generation;

internal static class HttpCall
{
    public static async Task<(string? Text, (ReplyStatus Status, string Detail)? Failure, int LatencyMs)> SendAsync(HttpClient http,
        HttpRequestMessage request, TimeSpan timeout, CancellationToken ct)
    {
        using var deadline = CancellationTokenSource.CreateLinkedTokenSource(ct);
        deadline.CancelAfter(timeout);
        var clock = Stopwatch.StartNew();
        try
        {
            using var response = await http.SendAsync(request, deadline.Token);
            var text = await response.Content.ReadAsStringAsync(deadline.Token);
            var latencyMs = (int)clock.ElapsedMilliseconds;
            if (!response.IsSuccessStatusCode)
            {
                var status = (int)response.StatusCode;
                return (null, (GenerationChain.StatusForHttpFailure(status), $"HTTP {status}"), latencyMs);
            }
            return (text, null, latencyMs);
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            // Our deadline fired, not the caller's cancellation: an outage.
            return (null, (ReplyStatus.Unavailable, "timeout"), (int)clock.ElapsedMilliseconds);
        }
        catch (HttpRequestException e)
        {
            return (null, (ReplyStatus.Unavailable, $"connection failure: {e.HttpRequestError}"), (int)clock.ElapsedMilliseconds);
        }
    }

    // A 200 whose body is not the documented shape is a fault, not an outage, so the fallback never hides it.
    public static bool IsShapeError(Exception e) =>
        e is JsonException or KeyNotFoundException or InvalidOperationException or IndexOutOfRangeException or ArgumentOutOfRangeException;
}
