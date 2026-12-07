using CityCouncilServices.Data;
using CityCouncilServices.Models;
using Microsoft.EntityFrameworkCore;

namespace CityCouncilServices.Services;

public class BookingService(AppDbContext db, EmployeeAvailabilityService availability)
{
    public async Task<(bool Ok, string Message)> CreateAsync(
        int citizenId, int serviceId, int intervalId, string? description)
    {
        await using var tx = await db.Database.BeginTransactionAsync(
            System.Data.IsolationLevel.Serializable);

        var slot = await db.TimeIntervals
            .Include(x => x.Schedule)
            .ThenInclude(x => x.Service)
            .SingleOrDefaultAsync(x => x.Id == intervalId);

        if (slot is null)
            return (false, "Обраний часовий інтервал не знайдено.");

        if (slot.Schedule.CodeService != serviceId)
            return (false, "Обраний інтервал не належить цій адміністративній послузі.");

        var now = DateTime.Now;
        if (!slot.IsAvailable || slot.Schedule.ScheduleDate.Date < now.Date ||
            (slot.Schedule.ScheduleDate.Date == now.Date && slot.StartTime <= now.TimeOfDay))
            return (false, "Цей час уже недоступний. Оновіть сторінку та оберіть інший інтервал.");

        if (!slot.Schedule.Service.IsActive)
            return (false, "Послуга наразі недоступна.");

        if (!await availability.IsActiveAsync(slot.Schedule.CodeEmployee))
            return (false, "Працівник тимчасово не приймає. Оберіть інший доступний час.");

        var employee = await db.Employees.Include(x => x.User).SingleAsync(x => x.Id == slot.Schedule.CodeEmployee);
        if (!EmployeeServiceRules.CanProvide(employee.Position, slot.Schedule.Service.Name))
            return (false, "Цей працівник не спеціалізується на вибраній послузі.");

        // Один працівник не може приймати двох громадян одночасно,
        // навіть якщо це різні послуги з окремими графіками.
        var employeeBookings = await db.Applications
            .Include(a => a.TimeInterval).ThenInclude(t => t.Schedule)
            .Include(a => a.History).ThenInclude(h => h.Status)
            .Where(a => a.CodeEmployee == employee.Id &&
                        a.TimeInterval.Schedule.ScheduleDate == slot.Schedule.ScheduleDate)
            .ToListAsync();
        var hasEmployeeConflict = employeeBookings.Any(a =>
            ApplicationStatusRules.IsActive(ApplicationStatusRules.CurrentName(a)) &&
            a.TimeInterval.StartTime < slot.EndTime && a.TimeInterval.EndTime > slot.StartTime);
        if (hasEmployeeConflict)
            return (false, "У цього працівника на цей час уже є інший запис. Оберіть інше вільне віконце.");

        if (!await db.Citizens.AnyAsync(x => x.Id == citizenId))
            return (false, "Обліковий запис громадянина не знайдено.");

        // Один громадянин не може бути записаний на дві послуги на одну дату й час
        // (ідеться про будь-яке перетинання часу, а не лише про однакові початок і кінець).
        var citizenBookings = await db.Applications
            .Include(a => a.TimeInterval).ThenInclude(t => t.Schedule)
            .Include(a => a.Service)
            .Include(a => a.History).ThenInclude(h => h.Status)
            .Where(a => a.CodeCitizen == citizenId &&
                        a.TimeInterval.Schedule.ScheduleDate == slot.Schedule.ScheduleDate)
            .ToListAsync();
        var citizenConflict = citizenBookings.FirstOrDefault(a =>
            ApplicationStatusRules.IsActive(ApplicationStatusRules.CurrentName(a)) &&
            a.TimeInterval.StartTime < slot.EndTime && a.TimeInterval.EndTime > slot.StartTime);
        if (citizenConflict != null)
            return (false, $"Ви вже записані на цей час: заявка №{citizenConflict.Id} («{citizenConflict.Service.Name}», {citizenConflict.TimeInterval.StartTime:hh\\:mm}–{citizenConflict.TimeInterval.EndTime:hh\\:mm}). На одну дату й час можна мати лише один запис — оберіть інший час.");

        var app = new Application
        {
            CodeCitizen = citizenId,
            CodeEmployee = slot.Schedule.CodeEmployee,
            CodeService = slot.Schedule.CodeService,
            CodeTimeInterval = slot.Id,
            Description = description?.Trim()
        };

        slot.IsAvailable = false;
        db.Applications.Add(app);
        await db.SaveChangesAsync();

        var status = await db.ApplicationStatuses.SingleAsync(x => x.Name == "Нова");
        db.ApplicationHistory.Add(new ApplicationHistory
        {
            CodeApplication = app.Id,
            CodeStatus = status.Id,
            CodeEmployee = slot.Schedule.CodeEmployee,
            Comment = "Заявку зареєстровано. Очікуйте на опрацювання працівником."
        });

        await db.SaveChangesAsync();
        await tx.CommitAsync();
        return (true, $"Заявку №{app.Id} успішно створено.");
    }

    /// <summary>
    /// Звільняє часовий інтервал заявки, яку скасовано або відхилено. Applications.Code_time_interval унікальний,
    /// тому заявку переносимо на закритий архівний інтервал, а початковий знову відкриваємо (якщо він у майбутньому
    /// і працівник активний). Транзакцію та SaveChanges виконує викликаючий код.
    /// Повертає true, якщо початковий інтервал знову відкрито для запису.
    /// </summary>
    public async Task<bool> ReleaseSlotAsync(Application application)
    {
        var original = application.TimeInterval;
        var archive = new TimeInterval
        {
            CodeSchedule = original.CodeSchedule,
            StartTime = original.StartTime,
            EndTime = original.EndTime,
            IsAvailable = false
        };
        db.TimeIntervals.Add(archive);
        await db.SaveChangesAsync();
        application.CodeTimeInterval = archive.Id;

        var now = DateTime.Now;
        var isFuture = original.Schedule.ScheduleDate.Date > now.Date ||
                       (original.Schedule.ScheduleDate.Date == now.Date && original.StartTime > now.TimeOfDay);
        original.IsAvailable = isFuture && await availability.IsActiveAsync(original.Schedule.CodeEmployee);
        return original.IsAvailable;
    }
}
