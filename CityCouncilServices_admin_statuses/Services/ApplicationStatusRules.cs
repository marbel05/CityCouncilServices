using CityCouncilServices.Models;

namespace CityCouncilServices.Services;

/// <summary>Єдине місце, де визначено, що означає той чи інший статус заявки для часових інтервалів.</summary>
public static class ApplicationStatusRules
{
    // Заявка більше не займає час працівника та громадянина.
    private static readonly string[] Inactive = { "Скасована", "Виконана", "Відхилена", "Потребує повторного запису" };

    // Заявка звільняє свій часовий інтервал (інтервал можна відкрити для інших громадян).
    private static readonly string[] Releasing = { "Скасована", "Відхилена", "Потребує повторного запису" };

    /// <summary>Поточний статус = останній запис історії (за датою, а при збігу — за Id).</summary>
    public static string CurrentName(Application application) =>
        application.History
            .OrderByDescending(h => h.ChangeDate)
            .ThenByDescending(h => h.Id)
            .FirstOrDefault()?.Status?.Name ?? "Нова";

    /// <summary>Чи займає заявка час (Нова, В обробці, Підтверджена).</summary>
    public static bool IsActive(string statusName) => !Inactive.Contains(statusName);

    /// <summary>CSS-клас кольору позначки статусу (status-pill st-*).</summary>
    public static string Css(string statusName) => statusName switch
    {
        "Нова" => "st-new",
        "В обробці" or "В опрацюванні" or "Підтверджена" => "st-progress",
        "Виконана" => "st-done",
        "Відхилена" => "st-rejected",
        "Скасована" => "st-cancelled",
        "Потребує повторного запису" => "st-retry",
        _ => "st-new"
    };

    /// <summary>Чи звільняє такий статус часовий інтервал.</summary>
    public static bool ReleasesSlot(string statusName) => Releasing.Contains(statusName);
}

/// <summary>Правила відображення часових інтервалів у кабінеті адміністратора.</summary>
public static class SlotDisplay
{
    /// <summary>Інтервал зайнятий, якщо до нього прив'язана заявка, яка його не звільнила.</summary>
    public static bool IsBooked(TimeInterval slot) =>
        slot.Application != null && !ApplicationStatusRules.ReleasesSlot(ApplicationStatusRules.CurrentName(slot.Application));

    /// <summary>
    /// Для однакових початку й кінця може існувати кілька записів (архівні інтервали скасованих заявок).
    /// Показуємо найважливіший: зайнятий → без заявки та відкритий → без заявки → будь-який.
    /// </summary>
    public static TimeInterval Pick(IEnumerable<TimeInterval> group) =>
        group.OrderByDescending(x => IsBooked(x))
             .ThenByDescending(x => x.Application == null)
             .ThenByDescending(x => x.IsAvailable)
             .First();
}
