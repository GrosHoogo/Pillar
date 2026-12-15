using Windows.ApplicationModel.Appointments;

namespace Pillar.App.Services;

public enum CalendarAccess { Unknown, Granted, Denied, Unavailable }
public sealed record CalendarEvent(string Id, string Title, DateTimeOffset Start, DateTimeOffset End, bool IsAllDay)
{
    public bool IsCurrent(DateTimeOffset now) => !IsAllDay && Start <= now && now < End;
}

/// <summary>
/// Upcoming events from the calendars Windows knows about (Outlook, Microsoft account, Google or iCloud added in
/// Windows settings), read-only. Access is requested only when the user taps the button.
/// </summary>
public sealed class CalendarService
{
    public async Task<(CalendarAccess Access, IReadOnlyList<CalendarEvent> Events)> LoadAsync(CancellationToken ct)
    {
        try
        {
            var store = await AppointmentManager.RequestStoreAsync(AppointmentStoreAccessType.AllCalendarsReadOnly).AsTask(ct);
            if (store is null) return (CalendarAccess.Denied, Array.Empty<CalendarEvent>());
            var now = DateTimeOffset.Now;
            var found = await store.FindAppointmentsAsync(now.AddHours(-1), TimeSpan.FromDays(2)).AsTask(ct);
            var events = found.Where(a => a.StartTime + a.Duration > now)
                .OrderBy(a => a.StartTime).Take(6)
                .Select(a => new CalendarEvent(a.LocalId, string.IsNullOrWhiteSpace(a.Subject) ? "Untitled" : a.Subject,
                    a.StartTime, a.StartTime + a.Duration, a.AllDay)).ToList();
            return (CalendarAccess.Granted, events);
        }
        catch (UnauthorizedAccessException) { return (CalendarAccess.Denied, Array.Empty<CalendarEvent>()); }
        catch (Exception e) when (e is System.Runtime.InteropServices.COMException or InvalidOperationException or TaskCanceledException
                                     or OperationCanceledException or NotSupportedException)
        {
            return (CalendarAccess.Unavailable, Array.Empty<CalendarEvent>());
        }
    }
}
