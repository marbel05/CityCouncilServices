using CityCouncilServices.Data;
using Microsoft.EntityFrameworkCore;

namespace CityCouncilServices.Services;

public enum NotificationKind { Info, Success, Warning, Danger }

/// <summary>Одне сповіщення громадянина. Формується з історії обробки його заявок (таблиця ApplicationHistory).</summary>
public sealed record NotificationItem(
    int ApplicationId, string Title, string Text, string Service, string Visit,
    DateTime Date, NotificationKind Kind, bool IsUnread)
{
    public string Css => Kind switch
    {
        NotificationKind.Success => "success",
        NotificationKind.Warning => "warning",
        NotificationKind.Danger => "danger",
        _ => "info"
    };

    public string Icon => Kind switch
    {
        NotificationKind.Success => "✔",
        NotificationKind.Warning => "!",
        NotificationKind.Danger => "✕",
        _ => "i"
    };
}

/// <summary>Дані для дзвіночка у шапці сайту.</summary>
public sealed record NotificationBellVm(int Unread, IReadOnlyList<NotificationItem> Recent);

/// <summary>
/// Сповіщення громадянина про зміну стану його записів: скасування, перенесення до іншого працівника,
/// потребу повторного запису, початок обробки, виконання чи відхилення заявки.
/// Окремої таблиці для них не потрібно: джерелом є ApplicationHistory, а відмітка «прочитано»
/// зберігається у cookie браузера (дата останнього перегляду).
/// </summary>
public static class NotificationService
{
    private const string CookiePrefix = "cc.notif.seen.";
    private const string ItemsKey = "cc.notif.seen.override";

    public static async Task<List<NotificationItem>> LoadAsync(AppDbContext db, int userId, DateTime seenUntil, int take = 100)
    {
        var rows = await db.ApplicationHistory
            .Where(h => h.Application.Citizen.CodeUser == userId)
            .OrderByDescending(h => h.ChangeDate).ThenByDescending(h => h.Id)
            .Select(h => new
            {
                h.Id,
                h.CodeApplication,
                Status = h.Status.Name,
                h.ChangeDate,
                h.Comment,
                Service = h.Application.Service.Name,
                Date = h.Application.TimeInterval.Schedule.ScheduleDate,
                Start = h.Application.TimeInterval.StartTime
            })
            .Take(take * 2)
            .ToListAsync();

        var result = new List<NotificationItem>();
        foreach (var r in rows)
        {
            var comment = r.Comment?.Trim() ?? "";
            var moved = comment.Contains("перенесено", StringComparison.OrdinalIgnoreCase);

            // Первинна реєстрація заявки та самостійне скасування — це дії самого громадянина, а не сповіщення.
            if (r.Status == "Нова" && !moved) continue;
            if (r.Status == "Скасована" && comment.StartsWith("Громадянин самостійно", StringComparison.OrdinalIgnoreCase)) continue;

            var (title, kind) = Describe(r.Status, moved);
            var text = comment.Length > 0 ? comment : DefaultText(r.Status);
            var visit = $"{r.Date:dd.MM.yyyy} о {r.Start:hh\\:mm}";
            result.Add(new NotificationItem(r.CodeApplication, title, text, r.Service, visit,
                r.ChangeDate, kind, r.ChangeDate > seenUntil));
            if (result.Count >= take) break;
        }
        return result;
    }

    private static (string Title, NotificationKind Kind) Describe(string status, bool moved)
    {
        if (moved) return ("Запис перенесено до іншого працівника", NotificationKind.Warning);
        return status switch
        {
            "Скасована" => ("Запис скасовано", NotificationKind.Danger),
            "Потребує повторного запису" => ("Потрібен повторний запис", NotificationKind.Warning),
            "В обробці" or "В опрацюванні" => ("Заявку взято в обробку", NotificationKind.Info),
            "Підтверджена" => ("Запис підтверджено", NotificationKind.Success),
            "Виконана" => ("Заявку виконано", NotificationKind.Success),
            "Відхилена" => ("Заявку відхилено", NotificationKind.Danger),
            _ => ($"Статус заявки: {status}", NotificationKind.Info)
        };
    }

    private static string DefaultText(string status) => status switch
    {
        "Скасована" => "Ваш запис скасовано.",
        "Виконана" => "Адміністративну послугу надано.",
        "Відхилена" => "Заявку відхилено.",
        "В обробці" or "В опрацюванні" => "Працівник розпочав опрацювання вашої заявки.",
        _ => "Статус вашої заявки оновлено."
    };

    /// <summary>Момент, до якого сповіщення вважаються прочитаними (за замовчуванням — жодне не прочитане).</summary>
    public static DateTime ReadSeen(HttpContext http, int userId)
    {
        if (http.Items.TryGetValue(ItemsKey, out var overridden) && overridden is DateTime d) return d;
        if (http.Request.Cookies.TryGetValue(CookiePrefix + userId, out var raw) &&
            long.TryParse(raw, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var ticks) &&
            ticks > DateTime.MinValue.Ticks && ticks <= DateTime.MaxValue.Ticks)
            return new DateTime(ticks);
        return DateTime.MinValue;
    }

    /// <summary>Позначає всі наявні сповіщення прочитаними.</summary>
    public static void MarkSeen(HttpContext http, int userId)
    {
        var now = DateTime.Now;
        http.Items[ItemsKey] = now;
        http.Response.Cookies.Append(CookiePrefix + userId,
            now.Ticks.ToString(System.Globalization.CultureInfo.InvariantCulture),
            new CookieOptions
            {
                Expires = DateTimeOffset.UtcNow.AddYears(1),
                HttpOnly = true,
                IsEssential = true,
                SameSite = SameSiteMode.Lax,
                Path = "/"
            });
    }
}
