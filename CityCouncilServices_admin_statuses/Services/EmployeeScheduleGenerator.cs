using CityCouncilServices.Data;
using CityCouncilServices.Models;
using Microsoft.EntityFrameworkCore;

namespace CityCouncilServices.Services;

/// <summary>
/// Формує стандартний графік на найближчі 30 календарних днів.
/// Якщо графік уже існує, відновлює лише відсутні інтервали, не змінюючи
/// стан наявних (зокрема вручну закритих або зайнятих) інтервалів.
/// </summary>
public class EmployeeScheduleGenerator(AppDbContext db, EmployeeAvailabilityService availability)
{
    public const int HorizonDays = 30;
    public const int SlotMinutes = 30;
    public static readonly TimeSpan WorkStart = new(9, 0, 0);
    public static readonly TimeSpan WorkEnd = new(18, 0, 0);

    public async Task<int> GenerateForEmployeeAsync(int employeeId)
    {
        var employee = await db.Employees.FirstOrDefaultAsync(x => x.Id == employeeId);
        if (employee == null || !await availability.IsActiveAsync(employeeId)) return 0;

        var services = (await db.AdministrativeServices
                .Where(x => x.IsActive)
                .ToListAsync())
            .Where(s => EmployeeServiceRules.CanProvide(employee.Position, s.Name))
            .ToList();
        if (services.Count == 0) return 0;

        var today = DateTime.Today;
        var until = today.AddDays(HorizonDays);
        var serviceIds = services.Select(x => x.Id).ToHashSet();

        await using var tx = await db.Database.BeginTransactionAsync();

        var schedules = await db.Schedules
            .Include(x => x.Intervals)
            .Where(x => x.CodeEmployee == employeeId &&
                        serviceIds.Contains(x.CodeService) &&
                        x.ScheduleDate >= today && x.ScheduleDate < until &&
                        x.StartTime == WorkStart && x.EndTime == WorkEnd)
            .ToListAsync();

        var existingKeys = schedules
            .Select(x => (x.ScheduleDate.Date, x.CodeService))
            .ToHashSet();

        for (var date = today; date < until; date = date.AddDays(1))
        {
            if (date.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday) continue;

            foreach (var service in services)
            {
                if (existingKeys.Contains((date.Date, service.Id))) continue;

                var schedule = new Schedule
                {
                    CodeEmployee = employeeId,
                    CodeService = service.Id,
                    ScheduleDate = date.Date,
                    StartTime = WorkStart,
                    EndTime = WorkEnd
                };
                db.Schedules.Add(schedule);
                schedules.Add(schedule);
                existingKeys.Add((date.Date, service.Id));
            }
        }

        // Save first so newly created schedules receive their database IDs.
        await db.SaveChangesAsync();

        var todayTime = DateTime.Now.TimeOfDay;
        var intervalCount = 0;
        foreach (var schedule in schedules)
        {
            var existingIntervals = schedule.Intervals
                .Select(x => (x.StartTime, x.EndTime))
                .ToHashSet();

            for (var time = WorkStart; time < WorkEnd; time += TimeSpan.FromMinutes(SlotMinutes))
            {
                var end = time.Add(TimeSpan.FromMinutes(SlotMinutes));
                if (existingIntervals.Contains((time, end))) continue;

                // Минулі інтервали поточного дня та всі минулі дати не відкриваємо.
                var isFuture = schedule.ScheduleDate.Date > today ||
                               (schedule.ScheduleDate.Date == today && time > todayTime);

                db.TimeIntervals.Add(new TimeInterval
                {
                    CodeSchedule = schedule.Id,
                    StartTime = time,
                    EndTime = end,
                    IsAvailable = isFuture
                });
                intervalCount++;
            }
        }

        if (intervalCount > 0)
            await db.SaveChangesAsync();

        await tx.CommitAsync();
        return intervalCount;
    }

    public async Task<int> GenerateForAllEmployeesAsync()
    {
        var ids = await db.Employees.Select(x => x.Id).ToListAsync();
        var total = 0;
        foreach (var id in ids)
            total += await GenerateForEmployeeAsync(id);
        return total;
    }
}
